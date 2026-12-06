/// What the Lens knows of a tab the box no longer has: its last known name and sprite (null when this app never saw
/// it), its last summary, when this app saw it close, and the pin to wake it with when the box keeps it parked.
final class ClosedTab {
  const ClosedTab({this.title, this.sprite, this.parkedPinId, this.summary, this.closedAt});

  final String? title;
  final String? sprite;

  /// The parked session it became, to wake; null when it is gone for good.
  final String? parkedPinId;

  /// The sysop's last summary of it, kept dimmed under the sentence.
  final String? summary;

  /// When it went from the box's state while this app was watching; null when it closed before.
  final DateTime? closedAt;
}
