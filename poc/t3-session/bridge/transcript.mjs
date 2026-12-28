// Claude Code's transcript (JSONL) as a list of exchanges: one prompt and everything the agent did about it.
// Read only. An exchange: { id, kind, text, events, done }
//   kind    user (a person's message), command (/clear, !ls), task (a background task woke the agent)
//   events  { type: text | thinking, id, text } { type: tool, id, name, input } { type: result, id, text, patch, error }
//   done    '' while open, else end_turn | cancelled | refusal | max_tokens
import fs from 'node:fs';

const ENDS = new Set(['end_turn', 'stop_sequence', 'max_tokens', 'refusal']);
const NOISE = /^<(local-command-caveat|system-reminder|bash-stdout|bash-stderr|ide_|user-prompt-submit-hook)/;
const tag = (s, t) => (s.match(new RegExp(`<${t}>([\\s\\S]*?)</${t}>`)) || [])[1]?.trim() ?? '';
const plain = (s) => String(s).replace(/\x1b\[[0-9;]*m/g, '');
export const norm = (s) => String(s ?? '').replace(/\s+/g, ' ').trim();

// Claude Code wraps text pasted into its input box; the person never sees the wrapper
const unpaste = (s) => s.replace(/\n*<pasted_content id="[^"]*">\n([\s\S]*?)\n<\/pasted_content[^>]*>\n*/g, '$1');

const blocksText = (c) => (typeof c === 'string' ? c : (Array.isArray(c) ? c : []).map((b) => (b.type === 'text' ? b.text : b.type === 'image' ? '[image]' : '')).filter(Boolean).join('\n'));

function patchOf(r, input) {
  if (!r || typeof r !== 'object') return null;
  const path = r.filePath || input?.file_path;
  if (!path) return null;
  if (r.type === 'create' && typeof r.content === 'string') {
    const ls = r.content.replace(/\n$/, '').split('\n');
    return { path, op: 'add', text: `diff --git a${path} b${path}\nnew file mode 100644\n--- /dev/null\n+++ b${path}\n@@ -0,0 +1,${ls.length} @@\n${ls.map((l) => `+${l}`).join('\n')}\n` };
  }
  if (!Array.isArray(r.structuredPatch) || !r.structuredPatch.length) return null;
  const hunks = r.structuredPatch.map((h) => `@@ -${h.oldStart},${h.oldLines} +${h.newStart},${h.newLines} @@\n${h.lines.join('\n')}`).join('\n');
  return { path, op: 'modify', text: `diff --git a${path} b${path}\n--- a${path}\n+++ b${path}\n${hunks}\n` };
}

export class Transcript {
  constructor(file) {
    this.file = file;
    this.offset = 0;
    this.rest = Buffer.alloc(0);
    this.exchanges = [];
    this.inputs = new Map();
    this.grewAt = 0;
    this.usage = null;
    this.model = '';
  }

  get last() { return this.exchanges[this.exchanges.length - 1]; }

  // poll() -> true when something was read
  poll() {
    let size;
    try { size = fs.statSync(this.file).size; } catch { return false; }
    if (size <= this.offset) return false;
    const fd = fs.openSync(this.file, 'r');
    const buf = Buffer.alloc(size - this.offset);
    try { this.offset += fs.readSync(fd, buf, 0, buf.length, this.offset); } finally { fs.closeSync(fd); }
    const all = Buffer.concat([this.rest, buf]);
    const cut = all.lastIndexOf(10) + 1;
    this.rest = all.subarray(cut);
    for (const ln of all.subarray(0, cut).toString('utf8').split('\n')) {
      if (!ln) continue;
      let r; try { r = JSON.parse(ln); } catch { continue; }
      this.feed(r);
    }
    this.grewAt = Date.now();
    return true;
  }

  open(id, kind, text, at) {
    if (this.last && !this.last.done) this.last.done = 'end_turn';
    this.exchanges.push({ id, kind, text, at, events: [], done: '' });
  }

  add(ev) { if (this.last) { this.last.done = ''; this.last.events.push(ev); } }

  end(reason) { if (this.last && !this.last.done) this.last.done = reason; }

  feed(r) {
    if (r.isSidechain) return;
    const at = r.timestamp;
    if (r.type === 'attachment' && r.attachment?.type === 'queued_command') {
      const t = unpaste(blocksText(r.attachment.prompt));
      if (t.startsWith('<task-notification>')) this.task(r.uuid, t, at); else if (t) this.open(r.uuid, 'user', t, at);
      return;
    }
    if (r.type === 'system') {
      if (r.subtype === 'turn_duration') this.end('end_turn');
      if (r.subtype === 'local_command') this.user(r.uuid, String(r.content || ''), at);
      if (r.subtype === 'compact_boundary') this.add({ type: 'text', id: r.uuid, text: '_Context compacted in the terminal._' });
      return;
    }
    if (r.isMeta || r.isCompactSummary || !r.message) return;
    if (r.type === 'user') {
      const results = Array.isArray(r.message.content) ? r.message.content.filter((b) => b.type === 'tool_result') : [];
      for (const b of results) {
        const input = this.inputs.get(b.tool_use_id);
        this.add({ type: 'result', id: b.tool_use_id, error: !!b.is_error, text: plain(blocksText(b.content)), patch: patchOf(r.toolUseResult, input) });
      }
      if (!results.length || blocksText(r.message.content).startsWith('[Request interrupted')) this.user(r.uuid, unpaste(blocksText(r.message.content)), at);
    }
    if (r.type === 'assistant') {
      const m = r.message;
      if (m.model && m.model !== '<synthetic>') this.model = m.model;
      if (m.usage) this.usage = (m.usage.input_tokens || 0) + (m.usage.cache_read_input_tokens || 0) + (m.usage.cache_creation_input_tokens || 0) + (m.usage.output_tokens || 0);
      let words = false;
      for (const b of m.content || []) {
        if (b.type === 'text' && b.text.trim()) { words = true; this.add({ type: 'text', id: r.uuid, text: b.text }); }
        if (b.type === 'thinking' && b.thinking?.trim()) this.add({ type: 'thinking', id: r.uuid, text: b.thinking });
        if (b.type === 'tool_use') { this.inputs.set(b.id, b.input); this.add({ type: 'tool', id: b.id, name: b.name, input: b.input || {} }); }
      }
      if (words && (ENDS.has(m.stop_reason) || r.isApiErrorMessage)) this.end(['refusal', 'max_tokens'].includes(m.stop_reason) ? m.stop_reason : 'end_turn');
    }
  }

  task(id, t, at) { this.open(id, 'task', `Background task: ${tag(t, 'summary') || tag(t, 'status') || 'finished'}`, at); }

  user(id, raw, at) {
    const t = raw.trim();
    if (!t) return;
    if (t.startsWith('[Request interrupted')) return this.end('cancelled');
    if (t.startsWith('<task-notification>')) return this.task(id, t, at);
    if (t.startsWith('<command-name>') || t.startsWith('<command-message>')) {
      const name = tag(t, 'command-name');
      return this.open(id, 'command', `${name.startsWith('/') ? name : `/${name}`} ${tag(t, 'command-args')}`.trim(), at);
    }
    if (t.startsWith('<bash-input>')) return this.open(id, 'command', `!${tag(t, 'bash-input')}`, at);
    if (t.startsWith('<local-command-stdout>') || t.startsWith('<bash-stdout>')) {
      const out = plain(tag(t, 'local-command-stdout') || tag(t, 'bash-stdout'));
      if (out) this.add({ type: 'text', id, text: `\`\`\`\n${out}\n\`\`\`` });
      return this.end('end_turn');
    }
    if (NOISE.test(t)) return undefined;
    return this.open(id, 'user', raw, at);
  }
}
