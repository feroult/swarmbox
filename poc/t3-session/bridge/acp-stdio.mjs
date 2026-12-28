#!/usr/bin/env node
// The command T3 runs as its ACP agent (argument: the bridge's socket). It holds nothing: it joins T3's pipe to the bridge, so T3 may start and end it as it likes.
import net from 'node:net';

const s = net.connect(process.argv[2] || `${process.env.HOME}/poc/bridge.sock`);
s.on('error', (e) => { process.stderr.write(`SwarmBox bridge is not running: ${e.message}\n`); process.exit(1); });
s.on('close', () => process.exit(0));
process.stdin.pipe(s);
s.pipe(process.stdout);
