# The app's strings (gen-l10n)

Every string a person reads comes from `app_en.arb`, the template, through `AppLocalizations.of(context)` (or
`context.l10n`, from `l10n.dart`). `flutter pub get` and every build regenerate `generated/` from it (`../../../l10n.yaml`);
the generated files are committed, and `scripts/check.sh` fails when they are stale.

- **A new string:** add it to `app_en.arb` with its `@` entry (a `description` is required: it is what a translator reads),
  then use the generated getter. Never a literal in a widget.
- **Brazilian Portuguese (planned, 01-stack.md):** add `app_pt.arb` with `"@@locale": "pt"` and every key of `app_en.arb`
  translated (and `app_pt_BR.arb` only for what differs from `pt`). `supportedLocales` comes from the files, so nothing else
  changes; `flutter gen-l10n` lists the keys a file still lacks.
- Names the app does not translate: SwarmBox, Mocha, Latte, the protocol path.
