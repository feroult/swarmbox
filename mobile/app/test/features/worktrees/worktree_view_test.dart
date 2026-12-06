import 'package:flutter_test/flutter_test.dart';
import 'package:swarmbox/features/worktrees/domain/worktree_view.dart';

WorktreeView _view({
  int ahead = 2,
  int uncommitted = 0,
  bool canMerge = true,
  bool landed = false,
  MergeBlockReason? block,
  List<String> conflictFiles = const [],
  int mainUncommitted = 0,
}) => WorktreeView(
  worktreeId: 'wt_x',
  path: '~/r/.worktrees/x',
  branch: 'x',
  base: 'main',
  head: 'abcdef1',
  ahead: ahead,
  behind: 0,
  uncommitted: uncommitted,
  canMerge: canMerge,
  landed: landed,
  block: block,
  conflictFiles: conflictFiles,
  main: MainCheckoutView(branch: 'main', upstream: 'origin/main', uncommitted: mainUncommitted, ahead: 0, behind: 0),
);

void main() {
  test('commits that merge cleanly offer Merge', () {
    expect(_view().primary, WorktreePrimary.merge);
  });

  test('a dry-run conflict offers Resolve with the sysop', () {
    expect(_view(canMerge: false, conflictFiles: ['a.py']).primary, WorktreePrimary.resolve);
  });

  test('a block is not a conflict: no action, and why', () {
    final v = _view(canMerge: false, block: MergeBlockReason.baseMissing);
    expect(v.conflict, isFalse);
    expect(v.primary, WorktreePrimary.none);
    expect(v.noMergeReason, NoMergeReason.blocked);
  });

  test('nothing ahead, landed, or a dirty main checkout offer no merge', () {
    expect(_view(ahead: 0).noMergeReason, NoMergeReason.nothingToMerge);
    expect(_view(ahead: 0, landed: true).noMergeReason, NoMergeReason.landed);
    expect(_view(mainUncommitted: 2).noMergeReason, NoMergeReason.mainDirty);
  });

  test('removing loses work with commits not landed or files not committed', () {
    expect(_view().removeLosesWork, isTrue);
    expect(_view(ahead: 0, uncommitted: 1).removeLosesWork, isTrue);
    expect(_view(ahead: 0).removeLosesWork, isFalse);
    expect(_view(landed: true).removeLosesWork, isFalse);
  });
}
