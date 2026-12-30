// What a JavaScript test file (node:test) prints, in the words tests/support/runner.py reads from a unittest file.
export default async function* report(source) {
  let ran = 0;
  let skipped = 0;
  const skips = Object.create(null);
  const failed = [];
  const began = performance.now();
  for await (const { type, data } of source) {
    if (type === 'test:stdout' || type === 'test:stderr') yield data.message;
    if (type !== 'test:pass' && type !== 'test:fail') continue;
    if (data.details && data.details.type === 'suite' && type === 'test:pass') continue;
    if (type === 'test:pass') {
      ran += 1;
      if (data.skip !== undefined) {
        skipped += 1;
        const why = typeof data.skip === 'string' && data.skip.trim() ? data.skip.trim().replace(/\s+/g, ' ') : '(no reason given)';
        skips[why] = (skips[why] || 0) + 1;
      }
      continue;
    }
    const err = data.details.error;
    if (err && err.failureType === 'subtestsFailed') continue; // its tests say why
    ran += 1;
    failed.push(data.name);
    const cause = (err && err.cause) || err;
    yield `FAIL: ${data.name} (${data.file || ''}:${data.line || ''})\n${(cause && cause.stack) || cause}\n\n`;
  }
  if (skipped) yield `\nreap_run: skips ${JSON.stringify(skips)}\n`;
  yield `Ran ${ran} tests in ${((performance.now() - began) / 1000).toFixed(3)}s\n\n${failed.length ? `FAILED (failures=${failed.length}${skipped ? `, skipped=${skipped}` : ''})` : skipped ? `OK (skipped=${skipped})` : 'OK'}\n`;
}
