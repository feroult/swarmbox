#!/usr/bin/env node
// What T3 Code starts as its agent: it joins T3's pipe to the bridge and holds nothing, so T3 may start and end it as it likes. Argument: the
// bridge's socket.
import net from 'node:net';

const s = net.connect(process.argv[2]);
s.on('error', (err) => { process.stderr.write(`SwarmBox does not answer: ${err.message}\n`); process.exit(1); });
s.on('close', () => process.exit(0));
s.write(`${JSON.stringify({ box: { thread: process.env.T3CODE_THREAD_ID || null } })}\n`);
process.stdin.pipe(s);
s.pipe(process.stdout);
