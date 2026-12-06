# swarmbox_terminal

The app's live terminal (m-v1 1.13, `WS /agents/{id}/terminal/ws`): `TerminalBuffer` is the emulator the box's bytes are
written into (a replay starts it afresh at the PTY's size; UTF-8 split between two frames is joined), and
`SbTerminalSurface` draws it with the app's type and the theme's `SbTermPalette`: momentum scrollback, a "jump to live"
pill when scrolled up, a long press to select with the platform's copy menu. Nothing typed goes through it: the app
types with `POST /agents/{id}/send`.

The emulator is the `xterm` package (TerminalStudio), kept behind these two types so it can be replaced
(`docs/implementation/01-stack.md`, `04-terminal-voice-notifications.md`).
