/// The app's version, as `pubspec.yaml` says it (a test keeps the two equal): what a box's `min_app_version` is compared
/// with.
const appVersion = '0.1.0';

/// Whether [version] (`major.minor.patch`) is at least [min]; a version that is not one is never enough.
bool atLeastVersion(String version, String min) {
  List<int>? parts(String v) {
    final p = v.split('+').first.split('.');
    if (p.length != 3) return null;
    final n = p.map(int.tryParse).toList();
    return n.contains(null) ? null : n.cast<int>();
  }

  final a = parts(version);
  final b = parts(min);
  if (a == null || b == null) return false;
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return true;
}
