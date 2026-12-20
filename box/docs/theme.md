# The purple glow

One look for what SwarmBox draws outside the Web Studio's own theme: near-black, violet and gray, with a glow that lights up in the middle. The welcome of `swarmbox setup` sweeps that glow across its lines; the progress line of a pull, the colors of `ls` and `grep`, and the schemes for your own terminal below use the same few colors.

## The Web Studio's themes

The Web Studio and the cockpit come with eight themes, five dark and three light: **Catppuccin** (the default, `DEFAULT_THEME`),
**Purple Glow**, **Tokyo Night**, **Nord**, **Rosé Pine**, **Catppuccin Latte**, **Rosé Pine Dawn** and **Tokyo Night Day**. Pick one in
Settings › Appearance or with `Alt+T`; the choice is kept in the browser and in `~/.config/swarmbox/herdr-web-theme`, so the cockpit
follows it. Each theme carries the colors of the page and the 16 colors, cursor and selection of the browser terminal. Purple Glow is the
palette below.

## The palette: Purple Glow

| Role | Color | Where it is used |
|---|---|---|
| Background | `#0c0b10` | the browser terminal, the schemes below |
| Text | `#d4d4d8` | the browser terminal, the schemes below |
| Violet | `#a78bfa` | the glow of the welcome, `ls` folders (256-colour `141`) |
| Deep violet | `#6d28d9` | a selection, the active pane border |
| Lavender | `#c4b5fd` | the cursor, `ls` links (`183`), what `grep` finds |
| Grays | `#52525b` `#71717a` `#a1a1aa` | separators, dim text, words |
| The band | `#27222f` | what is "selected" (the current tab) |
| Signals | `#ff6b78` red, `#4ade80` green, `#fbbf24` amber, `#e879f9` fuchsia | errors, success, warnings, the bash mode of Claude Code: the usual hues, kept, in tones of the same family |

## The prompt: Mocha Rail

The Starship prompt follows the Web Studio's default theme, Catppuccin Mocha, rather than the purple glow, and speaks in the voice of the Claude Code status line below:

```
╭─ …/box/container/web ─ main !2?1 ─ node 24.22 ─ 4s
╰─ 1 ❯
```

| Piece | Mocha color |
|---|---|
| The rail `╭─` `╰─` and the `─` between pieces | surface2 `#585b70` |
| The directory, the `❯` | mauve `#cba6f7` |
| The branch | lavender `#b4befe` |
| The git status (`!` modified, `?` untracked, `+` staged, `↑↓` ahead and behind) | peach `#fab387` |
| A runtime (`node 24.22`, `py 3.13`), only in a project that has one | overlay1 `#7f849c` |
| How long a command took, from 2s | yellow `#f9e2af` |
| The exit code of a failed command, and the `❯` after it | maroon `#eba0ac` |

A failed command shows only its code, in a soft maroon on the rail, with no cross and no bold red. The command always starts in the same column, however long the path. The box-drawing characters join into one rail in terminals that draw
them as full cells (the Web Studio, Windows Terminal, Ghostty).

## Where each piece lives

| Part | File |
|---|---|
| The welcome of `swarmbox setup`, its cube (the favicon in half blocks) and its glow sweep | `welcome_ui_setup` and `w_cube` in `container/host/swarmbox-host` |
| The prompt | `container/config/starship.toml` |
| The themes of the Web Studio (page colors and terminal palette of each) | `THEMES` and `DEFAULT_THEME` in `container/web/herdr/public/app/themes.js` |
| The themes of the cockpit, and the saved choice | `HERDR_THEMES`, `DEFAULT_THEME` and `THEME_FILE` in `container/web/herdr/themes.mjs` |
| The line of a pull (`swarmbox update`) | `ui_c` in `container/host/swarmbox-host` |
| The 16 colors, the cursor and the selection of the browser terminal | the `xterm` block of the chosen theme in `container/web/herdr/public/app/themes.js` (the table above is Purple Glow's) |
| `ls` and `grep` | `LS_COLORS` and `GREP_COLORS` in `container/config/bashrc.sh`, in 256-colour numbers so they look the same in any terminal scheme |
| The messages of the scripts | `container/scripts/messages.sh` |

## Your own terminal

The box cannot paint the colors of the terminal you run it in: a selection made with `Shift` and dragged, the background and the 16 colors are your terminal's. These files give it the same
palette as the Purple Glow terminal of the Web Studio (`tests/fast/test_theme.py` checks that they agree):

- **Windows Terminal:** paste the scheme of [theme/windows-terminal.json](theme/windows-terminal.json) into `"schemes"` in `settings.json`, then set `"colorScheme": "SwarmBox Purple-Glow"` in your profile.
- **Ghostty:** copy [theme/ghostty](theme/ghostty) to `~/.config/ghostty/themes/swarmbox-purple-glow` and put `theme = swarmbox-purple-glow` in your config.
- **Claude Code:** copy [theme/claude-code.json](theme/claude-code.json) to `~/.claude/themes/swarmbox-purple-glow.json` and choose it with `/theme`. It sits on the dark theme and changes 29 colors: the selection, the
  periwinkle blue of permissions and suggestions, the cyan of background tasks, the box of the prompt, the gray of messages, Claude's own orange, and the tones of errors, successes and warnings. The colors that are
  signals of their own (the diffs, the colors of the subagents) are left alone.

## Claude Code: what is what on the screen

- **The line `⏵⏵ bypass permissions on (shift+tab to cycle)`** is the indicator of the permission mode, not the status line. Each mode has a color of the theme: `autoAccept` for accept edits, `planMode` for the plan mode,
  and `error` for bypass permissions (the rose of the palette, which is also the rose of an error).
- **The bars above and below the input box** are `promptBorder` (and `promptBorderShimmer` when it moves); in the bash mode the box takes `bashBorder`.
- **The status line** is a line you configure: Claude Code runs a command and prints what it prints. See [The status line of the agents](#the-status-line-of-the-agents).
- **The renderer:** the `claude` addon seeds `"tui": "default"`, the classic renderer, so the whole conversation scrolls in the terminal, the input with it; `"fullscreen"` (or `CLAUDE_CODE_NO_FLICKER=1`) is the alternate screen, where the input stays pinned at the bottom.

## The status line of the agents

`container/scripts/swarmbox-statusline.sh` (`swarmbox-statusline`) is the one status line of the agents that run a command for it,
Claude Code and the Antigravity CLI (`agy`), always on one line:

```
…/swarmbox  main !  Sonnet 5.5  34%  5h 71%
```

- It shows the last two folders, the branch (`!` when a tracked file changed), the model, how full the context is, and a usage limit only
  from 70%. It uses only the 16 colors of the terminal, so it follows the theme; `NO_COLOR` turns them off. When the width is known
  (`COLUMNS`, or agy's `terminal_width`) it drops the limits, then the model, then the branch.
- The `claude` addon seeds `"statusLine": {"type": "command", "command": "swarmbox-statusline"}` in `~/.claude/settings.json`, the
  `antigravity` addon the same in `~/.gemini/antigravity-cli/settings.json`, once and keeping every key you have; a removed key stays
  removed. `container/addons/antigravity/statusline.sh`, an older seeded path, hands its input to the same script.

## Antigravity CLI (`agy`)

The `antigravity` addon seeds `container/addons/antigravity/agent/settings.json` into `~/.gemini/antigravity-cli/settings.json` once,
mode `600`, never overwriting a key you have: the status line above, `altScreenMode: "never"` (the conversation scrolls inline),
`colorScheme: "tokyo night"`, `showFeedbackSurvey: false` and `allowNonWorkspaceAccess: true`. Change them inside `agy` with
`/statusline` or `/config`.

## Fonts

Nothing here needs a Nerd Font: the prompt and the pull line use plain box-drawing characters. The browser terminal asks for JetBrains Mono, SwarmBox Symbols, PureNerdFont, ui-monospace, SFMono-Regular, Menlo, Consolas and
any monospace, in that order. No setting changes that list, and the themes change only colors: it changes in the code
(`fontFamily` in `container/web/herdr/public/app/terminal.js`).
