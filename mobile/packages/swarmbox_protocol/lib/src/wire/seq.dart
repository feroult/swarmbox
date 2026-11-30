/// A position in the box's journal: `<epoch>:<n>` (04 §4.3). Inside an epoch `n` grows by one per event, with no gaps,
/// so a gap means a lost frame; another epoch means "reload from the snapshot".
final class Seq implements Comparable<Seq> {
  const Seq(this.epoch, this.n) : assert(n >= 0);

  /// Reads `e7:10452`. Throws a [FormatException] for anything else.
  factory Seq.parse(String text) {
    final m = _pattern.firstMatch(text);
    if (m == null) throw FormatException('not a seq (<epoch>:<n>)', text);
    return Seq(m.group(1)!, int.parse(m.group(2)!));
  }

  static final _pattern = RegExp(r'^([a-z0-9]{1,16}):(0|[1-9][0-9]*)$');

  final String epoch;
  final int n;

  /// The seq right after this one, in the same epoch.
  Seq get next => Seq(epoch, n + 1);

  /// Whether [other] comes right after this one: same epoch, `n + 1`.
  bool isFollowedBy(Seq other) => other.epoch == epoch && other.n == n + 1;

  /// Orders seqs of the same epoch; seqs of different epochs are not comparable.
  @override
  int compareTo(Seq other) {
    if (other.epoch != epoch) throw ArgumentError('seqs of different epochs ($epoch, ${other.epoch}) do not compare');
    return n.compareTo(other.n);
  }

  @override
  bool operator ==(Object other) => other is Seq && other.epoch == epoch && other.n == n;

  @override
  int get hashCode => Object.hash(epoch, n);

  @override
  String toString() => '$epoch:$n';
}
