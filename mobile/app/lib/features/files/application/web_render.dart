import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where the bundled Mermaid is (12.3.0, the box's own pinned bundle; `assets/web_render/NOTICE.md`).
const mermaidAsset = 'assets/web_render/mermaid.min.js';

/// The bundled Mermaid, read once the first diagram is shown and kept: the diagrams are drawn offline, never from the
/// network or the box.
final mermaidScriptProvider = FutureProvider<String>((ref) => rootBundle.loadString(mermaidAsset, cache: false));
