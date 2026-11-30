# swarmbox_ui

The look of the SwarmBox app: the Web Studio's Catppuccin palettes (Mocha, the Studio's default, and Latte, its light
flavour), the Material themes built from them (`SbTheme.dark()`, `SbTheme.light()`, with `SbColors` as a `ThemeExtension`)
and the fonts: Inter v4.1 for what is said (the themes' default) and JetBrains Mono v2.304 for the chrome, both
SIL OFL 1.1 (`fonts/*-OFL.txt`).

`flutter test` checks the palettes against the Studio's `themes.js` and `app.css` and the design's `design.css`.
