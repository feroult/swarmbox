# voice-v1: speech in, text out

**Draft.** The addon `voice` serves it, while it is installed ([box/docs/voice.md](../../box/docs/voice.md)).

| Call | Takes | Gives |
|---|---|---|
| `GET /v1` | | `hello` |
| `POST /v1/transcriptions` | the audio: `audio/wav`, 16 kHz, mono, 16 bits | `transcription` |

Anything that is not 2xx carries `error`.

- **The text goes back to who asked, and nowhere else.** Who asked decides whose it is: a bot, an agent, a field on the page.
- **Nothing is kept**, neither the audio nor the text.
- Nothing in the box changes, so a call has no name and no author: asking again is transcribing again.
