// The name of a session, whoever gives it: it shows what it says. No mark that turns the text around, nothing hidden between the letters, one spelling of each,
// and as many as fit a list, with no letter, flag or emoji cut in two.
const LONGEST = 60;
const CONTROLS = /[\p{Cc}\p{Zl}\p{Zp}]/gu;
const LONE_SURROGATES = /[\ud800-\udbff](?![\udc00-\udfff])|(?<![\ud800-\udbff])[\udc00-\udfff]/g;
const FORMAT = /\p{Cf}/gu;
const EMOJI_BEFORE_JOINER = /\p{Extended_Pictographic}[\u{fe0f}\u{1f3fb}-\u{1f3ff}]?$/u;
const EMOJI_AFTER_JOINER = /^\p{Extended_Pictographic}/u;
const FLAG_TAGS_BEFORE = /\u{1f3f4}[\u{e0020}-\u{e007e}]*$/u;
const graphemes = new Intl.Segmenter('en', { granularity: 'grapheme' });

function keepsFormatChar(ch, at, s) {
  const cp = ch.codePointAt(0);
  if (cp === 0x200d) return EMOJI_BEFORE_JOINER.test(s.slice(0, at)) && EMOJI_AFTER_JOINER.test(s.slice(at + 1));
  if (cp >= 0xe0020 && cp <= 0xe007f) return FLAG_TAGS_BEFORE.test(s.slice(0, at));
  return false;
}

/** A title as it is kept: '' when nothing of it can be read. */
export function titleOf(raw) {
  const s = String(raw || '')
    .replace(LONE_SURROGATES, '')
    .replace(CONTROLS, ' ')
    .replace(FORMAT, (ch, at, all) => (keepsFormatChar(ch, at, all) ? ch : ''))
    .normalize('NFC')
    .replace(/\s+/g, ' ')
    .trim();
  if (s.length <= LONGEST) return s;
  let out = '';
  let n = 0;
  for (const { segment } of graphemes.segment(s)) {
    if (++n > LONGEST) break;
    out += segment;
  }
  return out.trimEnd();
}
