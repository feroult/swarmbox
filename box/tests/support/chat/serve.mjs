// The chat engine with the fake agent, at the socket the rest of the box looks for it ($WORLD/run/chat/engine.sock): for the tests of what
// uses it (swarmbox-tabs, the Studio). Says "ready" and runs until its input ends. REAL_TABS=1: it opens terminals with swarmbox-tabs.
import fs from 'node:fs';
import { T, boot, fakeTabs, finish } from './fake_world.mjs';

fs.mkdirSync(`${T}/run/chat`, { recursive: true });
await boot({ real: true, sock: `${T}/run/chat/engine.sock`, ...(process.env.REAL_TABS ? {} : { tabs: fakeTabs() }) });
console.log('ready');
process.stdin.on('end', finish).resume();
