/// What the Lens knows of a tab the box no longer has: its last known name and sprite (null when this app never saw
/// it), and the pin to wake it with when the box keeps it parked.
final class ClosedTab {
  const ClosedTab({this.title, this.sprite, this.parkedPinId});

  final String? title;
  final String? sprite;

  /// The parked session it became, to wake; null when it is gone for good.
  final String? parkedPinId;
}
