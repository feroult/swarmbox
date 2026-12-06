# web_render assets

- `mermaid.min.js`: Mermaid 12.3.0 (MIT, https://github.com/mermaid-js/mermaid), `package/dist/mermaid.min.js` of the npm
  tarball `mermaid-12.3.0.tgz` (SHA-256 `be0684e8d20bfc874df12c0f04927a5c482f57f2200eec54cca52a4583fd4040`), the same
  bundle the box serves at `/vendor/mermaid.js` (`box/Dockerfile`, `box/THIRD_PARTY_NOTICES.md`). The bundle keeps the
  license comments of what it contains (d3, dompurify, dagre-d3-es…).
- Used only by the app's one WebView (`lib/features/files/presentation/web_render_view.dart`), offline: the page that
  draws a diagram is loaded as a string, with a policy that fetches nothing.
- To update: download the new tarball, check its SHA-256, extract `package/dist/mermaid.min.js` here, and bump the
  version in this file, `pubspec.yaml` and `lib/features/files/application/web_render.dart`.
