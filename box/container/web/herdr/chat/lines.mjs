// Lines of a byte stream, cut at "\n" only. Node's readline also cuts at U+2028 and U+2029, which JSON.stringify leaves raw inside a
// string: one such character in an agent's answer would break its message in two.
export function lineReader(onLine) {
  let parts = [];
  return (chunk) => {
    let from = 0;
    for (;;) {
      const at = chunk.indexOf(10, from);
      if (at < 0) break;
      parts.push(chunk.subarray(from, at));
      const line = parts.length === 1 ? parts[0] : Buffer.concat(parts);
      parts = [];
      from = at + 1;
      if (line.length) onLine(line.toString('utf8'), line.length + 1);
      else onLine('', 1);
    }
    if (from < chunk.length) parts.push(chunk.subarray(from));
  };
}

export function parseJson(text) {
  try { return JSON.parse(text); } catch (_) { return undefined; }
}
