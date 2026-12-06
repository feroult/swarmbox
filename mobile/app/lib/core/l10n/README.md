# The app's strings (gen-l10n)

Every string a person reads comes from `app_en.arb`, the template, through `AppLocalizations.of(context)` (or
`context.l10n`, from `l10n.dart`). `flutter pub get` and every build regenerate `generated/` from it (`../../../l10n.yaml`);
the generated files are committed, and `scripts/check.sh` fails when they are stale.

- **A new string:** add it to `app_en.arb` with its `@` entry (a `description` is required: it is what a translator reads),
  then use the generated getter. Never a literal in a widget.
- **Brazilian Portuguese:** `app_pt.arb` (`"@@locale": "pt"`) has every key of `app_en.arb`, with the same placeholders
  (`test/features/language_test.dart` fails otherwise); a new key goes in both. Word it with the Studio's pt-BR glossary
  (the header of `box/container/web/herdr/public/app/i18n/index.js`). Settings › Language chooses System, English or
  Português; `?lang=pt` opens the web app in it.
- **Material's own words** (a text field's menu, dialogs) come from `material_ui`'s `GlobalMaterialLocalizations`,
  which `app.dart` adds: `flutter_localizations`' are another type that `material_ui`'s widgets do not read.
- Names the app does not translate: SwarmBox, Mocha, Latte, the protocol path.
