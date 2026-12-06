/// The kinds of touch feedback the components ask for (mobile plan §0.5: haptics on commitments). The package stays
/// free of plugins and settings: a component calls its optional `onHaptic` with one of these, and the app plays it, or
/// not, as its Settings say.
enum SbHaptic {
  /// A detent: a choice changed, or a hold's tick.
  selection,

  /// A small commitment (Deny, a release).
  light,

  /// A press that starts something (Speak, a refresh).
  medium,

  /// A commitment made (Allow).
  heavy,

  /// Something arrived that wants you (an approval while the app is in front), the way a notification feels.
  notify,
}

/// Where a component's haptics go: the app plays [SbHaptic]s through its own provider.
typedef SbHapticCallback = void Function(SbHaptic kind);
