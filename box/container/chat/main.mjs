#!/usr/bin/env node
// The engine of the Chat as a service of the box (docs/chat-mode.md): `swarmbox-chat run` starts it, under a supervisor of entrypoint.sh. Its agents
// belong to processes of their own (holder.mjs), so they go on working while it is away.
import { createApi, socketOf } from './api.mjs';
import { createEngine } from './engine.mjs';
import { serve } from '../api/service.mjs';

await serve({
  name: 'chat', sock: socketOf(),
  make: async ({ log }) => {
    const engine = createEngine({ log });
    await engine.start();
    return { server: createApi(engine), start: () => {}, stop: () => engine.stop(), about: () => `${engine.chats.size} chats` };
  },
});
