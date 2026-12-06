/// What home's connection banner says, as the Studio's (`connView` in public/app/state.js): nothing while the box is
/// followed live; [lost] as soon as the link is gone (the last state stays, dimmed); [stuck] once it has been gone for
/// [LinkBanner.stuckAfter] (say what to check, offer Retry); [back] for [LinkBanner.backFor] after it returned.
enum LinkBanner {
  none,
  lost,
  stuck,
  back;

  /// How long the link is lost before the banner says "still trying" and offers Retry (the Studio's
  /// `CONN_HINT_AFTER_MS`).
  static const stuckAfter = Duration(seconds: 10);

  /// How long "Back online" stays (the Studio's `CONN_BACK_MS`).
  static const backFor = Duration(seconds: 2);

  /// The box's last word is on screen, not what it says now.
  bool get offline => this == lost || this == stuck;
}
