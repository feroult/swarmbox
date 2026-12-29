# The refactor, step by step

What is done and what is left. Updated with every commit that closes a line; the order is that of section 4 of [arquitetura.html](arquitetura.html).
A stage is closed only when its fast tests, its slow tests in nested Podman and its end-to-end run are green.

## 1. The core
- [x] Chat engine: facts, `after_turn`, `if_idle`
- [x] `swarmbox-tabs watch`
- [x] `swarmbox-core`: journal, sessions, requests, conversations, WebSocket, `box-v1`
- [x] Service in the image: launcher, supervisor, Dockerfile
- [x] JavaScript test files in the runner; time budgets
- [x] Boundary guard with today's violations listed
- [x] End to end in nested Podman, with every agent ([PROOFS.md](PROOFS.md))
- [x] Slow suite in its container; mutation of the core, and of the api, t3, gateway and bots

## 2. Bots
- [x] `bots-v1`, the bots service, the Sysop as a definition
- [x] Studio and cockpit read it by the API only; `m-v1` and the old app leave
- [x] Slow suite in its container; end to end with a real model in nested Podman

## T3
- [x] The bridge on `box-v1` and `bots-v1`, the addon, end to end with T3 itself and every agent

## 3. The core owns the box
- [x] Jobs, administration, settings, usage
- [x] Worktrees, repositories, folders, merges that wait
- [x] The sessions over a restart: kept, parked, resumed
- [x] Power: what keeps the box awake, what wakes it, who is here, a box that slept
- [x] Sentinel: the core says what a session waits for and when a shell is at work; the Sysop follows its events
- [x] Previews: the core keeps what is shared and finds the servers; the gateway asks it for the routes
- [x] One command, `swarmbox`: every group in the box and from the host; the other programs are off the PATH

## The Sysop's model on the Chat engine
- [x] Closed profile per agent, the old engine leaves; end to end with Claude and with Antigravity as the model

## 4. The edge
- [x] Gateway: port, identity, pairing, notices, previews; voice returns text; Cloudflare setup

## New app
- [x] On the API: agents, bots and the box from the phone (`mobile/`)

On hold since 2026-12-29, by the owner: nothing more is done in `mobile/` until they ask. A change of a contract only regenerates its types.

## 5. Clean-up
- [x] The Studio asks only the API, and is a folder of finished pages that the gateway gives; its server is gone
- [x] The cockpit on the API, in a folder of its own; one agent registry in Node
- [x] The Sysop and the commands of the box on the API; the bus leaves; the list of violations is empty
- [x] The guides say what is there

For the parked app: show the `ask.input` and the `context.parts` of a conversation.
