// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint, type=warning, deprecated_member_use, deprecated_member_use_from_same_package
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'event_data.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$EventData {
  @override
  bool operator ==(Object other) {
    return identical(this, other) || (other.runtimeType == runtimeType && other is EventData);
  }

  @override
  int get hashCode => runtimeType.hashCode;

  @override
  String toString() {
    return 'EventData()';
  }
}

/// @nodoc
class $EventDataCopyWith<$Res> {
  $EventDataCopyWith(EventData _, $Res Function(EventData) __);
}

/// Adds pattern-matching-related methods to [EventData].
extension EventDataPatterns on EventData {
  /// A variant of `map` that fallback to returning `orElse`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeMap<TResult extends Object?>({
    TResult Function(AgentAdded value)? agentAdded,
    TResult Function(AgentUpdated value)? agentUpdated,
    TResult Function(AgentStatusChanged value)? agentStatus,
    TResult Function(AgentRemoved value)? agentRemoved,
    TResult Function(SysopStateChanged value)? sysopState,
    TResult Function(GoalCreated value)? goalCreated,
    TResult Function(GoalStarted value)? goalStarted,
    TResult Function(GoalStepped value)? goalStep,
    TResult Function(GoalSay value)? goalSay,
    TResult Function(GoalEndedEvent value)? goalEnded,
    TResult Function(ApprovalPending value)? approvalPending,
    TResult Function(ApprovalResolvedEvent value)? approvalResolved,
    TResult Function(QuestionPending value)? questionPending,
    TResult Function(QuestionResolvedEvent value)? questionResolved,
    TResult Function(FolderUpdated value)? folderUpdated,
    TResult Function(FolderRemoved value)? folderRemoved,
    TResult Function(WorktreeUpdated value)? worktreeUpdated,
    TResult Function(WorktreeRemoved value)? worktreeRemoved,
    TResult Function(ParkedUpdated value)? parkedUpdated,
    TResult Function(ParkedRemoved value)? parkedRemoved,
    TResult Function(AgentDialogOpenedEvent value)? agentDialogOpened,
    TResult Function(AgentDialogResolvedEvent value)? agentDialogResolved,
    TResult Function(AgentStalledEvent value)? agentStalled,
    TResult Function(SysopNotifyEvent value)? sysopNotify,
    TResult Function(BoxThemeEvent value)? boxTheme,
    TResult Function(UnknownEvent value)? unknown,
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case AgentAdded() when agentAdded != null:
        return agentAdded(_that);
      case AgentUpdated() when agentUpdated != null:
        return agentUpdated(_that);
      case AgentStatusChanged() when agentStatus != null:
        return agentStatus(_that);
      case AgentRemoved() when agentRemoved != null:
        return agentRemoved(_that);
      case SysopStateChanged() when sysopState != null:
        return sysopState(_that);
      case GoalCreated() when goalCreated != null:
        return goalCreated(_that);
      case GoalStarted() when goalStarted != null:
        return goalStarted(_that);
      case GoalStepped() when goalStep != null:
        return goalStep(_that);
      case GoalSay() when goalSay != null:
        return goalSay(_that);
      case GoalEndedEvent() when goalEnded != null:
        return goalEnded(_that);
      case ApprovalPending() when approvalPending != null:
        return approvalPending(_that);
      case ApprovalResolvedEvent() when approvalResolved != null:
        return approvalResolved(_that);
      case QuestionPending() when questionPending != null:
        return questionPending(_that);
      case QuestionResolvedEvent() when questionResolved != null:
        return questionResolved(_that);
      case FolderUpdated() when folderUpdated != null:
        return folderUpdated(_that);
      case FolderRemoved() when folderRemoved != null:
        return folderRemoved(_that);
      case WorktreeUpdated() when worktreeUpdated != null:
        return worktreeUpdated(_that);
      case WorktreeRemoved() when worktreeRemoved != null:
        return worktreeRemoved(_that);
      case ParkedUpdated() when parkedUpdated != null:
        return parkedUpdated(_that);
      case ParkedRemoved() when parkedRemoved != null:
        return parkedRemoved(_that);
      case AgentDialogOpenedEvent() when agentDialogOpened != null:
        return agentDialogOpened(_that);
      case AgentDialogResolvedEvent() when agentDialogResolved != null:
        return agentDialogResolved(_that);
      case AgentStalledEvent() when agentStalled != null:
        return agentStalled(_that);
      case SysopNotifyEvent() when sysopNotify != null:
        return sysopNotify(_that);
      case BoxThemeEvent() when boxTheme != null:
        return boxTheme(_that);
      case UnknownEvent() when unknown != null:
        return unknown(_that);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// Callbacks receives the raw object, upcasted.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case final Subclass2 value:
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult map<TResult extends Object?>({
    required TResult Function(AgentAdded value) agentAdded,
    required TResult Function(AgentUpdated value) agentUpdated,
    required TResult Function(AgentStatusChanged value) agentStatus,
    required TResult Function(AgentRemoved value) agentRemoved,
    required TResult Function(SysopStateChanged value) sysopState,
    required TResult Function(GoalCreated value) goalCreated,
    required TResult Function(GoalStarted value) goalStarted,
    required TResult Function(GoalStepped value) goalStep,
    required TResult Function(GoalSay value) goalSay,
    required TResult Function(GoalEndedEvent value) goalEnded,
    required TResult Function(ApprovalPending value) approvalPending,
    required TResult Function(ApprovalResolvedEvent value) approvalResolved,
    required TResult Function(QuestionPending value) questionPending,
    required TResult Function(QuestionResolvedEvent value) questionResolved,
    required TResult Function(FolderUpdated value) folderUpdated,
    required TResult Function(FolderRemoved value) folderRemoved,
    required TResult Function(WorktreeUpdated value) worktreeUpdated,
    required TResult Function(WorktreeRemoved value) worktreeRemoved,
    required TResult Function(ParkedUpdated value) parkedUpdated,
    required TResult Function(ParkedRemoved value) parkedRemoved,
    required TResult Function(AgentDialogOpenedEvent value) agentDialogOpened,
    required TResult Function(AgentDialogResolvedEvent value) agentDialogResolved,
    required TResult Function(AgentStalledEvent value) agentStalled,
    required TResult Function(SysopNotifyEvent value) sysopNotify,
    required TResult Function(BoxThemeEvent value) boxTheme,
    required TResult Function(UnknownEvent value) unknown,
  }) {
    final _that = this;
    switch (_that) {
      case AgentAdded():
        return agentAdded(_that);
      case AgentUpdated():
        return agentUpdated(_that);
      case AgentStatusChanged():
        return agentStatus(_that);
      case AgentRemoved():
        return agentRemoved(_that);
      case SysopStateChanged():
        return sysopState(_that);
      case GoalCreated():
        return goalCreated(_that);
      case GoalStarted():
        return goalStarted(_that);
      case GoalStepped():
        return goalStep(_that);
      case GoalSay():
        return goalSay(_that);
      case GoalEndedEvent():
        return goalEnded(_that);
      case ApprovalPending():
        return approvalPending(_that);
      case ApprovalResolvedEvent():
        return approvalResolved(_that);
      case QuestionPending():
        return questionPending(_that);
      case QuestionResolvedEvent():
        return questionResolved(_that);
      case FolderUpdated():
        return folderUpdated(_that);
      case FolderRemoved():
        return folderRemoved(_that);
      case WorktreeUpdated():
        return worktreeUpdated(_that);
      case WorktreeRemoved():
        return worktreeRemoved(_that);
      case ParkedUpdated():
        return parkedUpdated(_that);
      case ParkedRemoved():
        return parkedRemoved(_that);
      case AgentDialogOpenedEvent():
        return agentDialogOpened(_that);
      case AgentDialogResolvedEvent():
        return agentDialogResolved(_that);
      case AgentStalledEvent():
        return agentStalled(_that);
      case SysopNotifyEvent():
        return sysopNotify(_that);
      case BoxThemeEvent():
        return boxTheme(_that);
      case UnknownEvent():
        return unknown(_that);
    }
  }

  /// A variant of `map` that fallback to returning `null`.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case final Subclass value:
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? mapOrNull<TResult extends Object?>({
    TResult? Function(AgentAdded value)? agentAdded,
    TResult? Function(AgentUpdated value)? agentUpdated,
    TResult? Function(AgentStatusChanged value)? agentStatus,
    TResult? Function(AgentRemoved value)? agentRemoved,
    TResult? Function(SysopStateChanged value)? sysopState,
    TResult? Function(GoalCreated value)? goalCreated,
    TResult? Function(GoalStarted value)? goalStarted,
    TResult? Function(GoalStepped value)? goalStep,
    TResult? Function(GoalSay value)? goalSay,
    TResult? Function(GoalEndedEvent value)? goalEnded,
    TResult? Function(ApprovalPending value)? approvalPending,
    TResult? Function(ApprovalResolvedEvent value)? approvalResolved,
    TResult? Function(QuestionPending value)? questionPending,
    TResult? Function(QuestionResolvedEvent value)? questionResolved,
    TResult? Function(FolderUpdated value)? folderUpdated,
    TResult? Function(FolderRemoved value)? folderRemoved,
    TResult? Function(WorktreeUpdated value)? worktreeUpdated,
    TResult? Function(WorktreeRemoved value)? worktreeRemoved,
    TResult? Function(ParkedUpdated value)? parkedUpdated,
    TResult? Function(ParkedRemoved value)? parkedRemoved,
    TResult? Function(AgentDialogOpenedEvent value)? agentDialogOpened,
    TResult? Function(AgentDialogResolvedEvent value)? agentDialogResolved,
    TResult? Function(AgentStalledEvent value)? agentStalled,
    TResult? Function(SysopNotifyEvent value)? sysopNotify,
    TResult? Function(BoxThemeEvent value)? boxTheme,
    TResult? Function(UnknownEvent value)? unknown,
  }) {
    final _that = this;
    switch (_that) {
      case AgentAdded() when agentAdded != null:
        return agentAdded(_that);
      case AgentUpdated() when agentUpdated != null:
        return agentUpdated(_that);
      case AgentStatusChanged() when agentStatus != null:
        return agentStatus(_that);
      case AgentRemoved() when agentRemoved != null:
        return agentRemoved(_that);
      case SysopStateChanged() when sysopState != null:
        return sysopState(_that);
      case GoalCreated() when goalCreated != null:
        return goalCreated(_that);
      case GoalStarted() when goalStarted != null:
        return goalStarted(_that);
      case GoalStepped() when goalStep != null:
        return goalStep(_that);
      case GoalSay() when goalSay != null:
        return goalSay(_that);
      case GoalEndedEvent() when goalEnded != null:
        return goalEnded(_that);
      case ApprovalPending() when approvalPending != null:
        return approvalPending(_that);
      case ApprovalResolvedEvent() when approvalResolved != null:
        return approvalResolved(_that);
      case QuestionPending() when questionPending != null:
        return questionPending(_that);
      case QuestionResolvedEvent() when questionResolved != null:
        return questionResolved(_that);
      case FolderUpdated() when folderUpdated != null:
        return folderUpdated(_that);
      case FolderRemoved() when folderRemoved != null:
        return folderRemoved(_that);
      case WorktreeUpdated() when worktreeUpdated != null:
        return worktreeUpdated(_that);
      case WorktreeRemoved() when worktreeRemoved != null:
        return worktreeRemoved(_that);
      case ParkedUpdated() when parkedUpdated != null:
        return parkedUpdated(_that);
      case ParkedRemoved() when parkedRemoved != null:
        return parkedRemoved(_that);
      case AgentDialogOpenedEvent() when agentDialogOpened != null:
        return agentDialogOpened(_that);
      case AgentDialogResolvedEvent() when agentDialogResolved != null:
        return agentDialogResolved(_that);
      case AgentStalledEvent() when agentStalled != null:
        return agentStalled(_that);
      case SysopNotifyEvent() when sysopNotify != null:
        return sysopNotify(_that);
      case BoxThemeEvent() when boxTheme != null:
        return boxTheme(_that);
      case UnknownEvent() when unknown != null:
        return unknown(_that);
      case _:
        return null;
    }
  }

  /// A variant of `when` that fallback to an `orElse` callback.
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return orElse();
  /// }
  /// ```

  @optionalTypeArgs
  TResult maybeWhen<TResult extends Object?>({
    TResult Function(Agent agent)? agentAdded,
    TResult Function(Agent agent)? agentUpdated,
    TResult Function(AgentStatus status)? agentStatus,
    TResult Function(AgentRef agent)? agentRemoved,
    TResult Function(SysopStatus status)? sysopState,
    TResult Function(Goal goal)? goalCreated,
    TResult Function(GoalRef goal)? goalStarted,
    TResult Function(Step step)? goalStep,
    TResult Function(GoalSaid said)? goalSay,
    TResult Function(GoalEnded ended)? goalEnded,
    TResult Function(Approval approval)? approvalPending,
    TResult Function(ApprovalResolved resolved)? approvalResolved,
    TResult Function(Question question)? questionPending,
    TResult Function(QuestionResolved resolved)? questionResolved,
    TResult Function(Folder folder)? folderUpdated,
    TResult Function(FolderRef folder)? folderRemoved,
    TResult Function(Worktree worktree)? worktreeUpdated,
    TResult Function(WorktreeRef worktree)? worktreeRemoved,
    TResult Function(Parked parked)? parkedUpdated,
    TResult Function(ParkedRef parked)? parkedRemoved,
    TResult Function(AgentDialogOpened opened)? agentDialogOpened,
    TResult Function(AgentDialogResolved resolved)? agentDialogResolved,
    TResult Function(AgentStalled stalled)? agentStalled,
    TResult Function(SysopNotify notify)? sysopNotify,
    TResult Function(BoxThemeChanged changed)? boxTheme,
    TResult Function(String type, Map<String, Object?> data)? unknown,
    required TResult orElse(),
  }) {
    final _that = this;
    switch (_that) {
      case AgentAdded() when agentAdded != null:
        return agentAdded(_that.agent);
      case AgentUpdated() when agentUpdated != null:
        return agentUpdated(_that.agent);
      case AgentStatusChanged() when agentStatus != null:
        return agentStatus(_that.status);
      case AgentRemoved() when agentRemoved != null:
        return agentRemoved(_that.agent);
      case SysopStateChanged() when sysopState != null:
        return sysopState(_that.status);
      case GoalCreated() when goalCreated != null:
        return goalCreated(_that.goal);
      case GoalStarted() when goalStarted != null:
        return goalStarted(_that.goal);
      case GoalStepped() when goalStep != null:
        return goalStep(_that.step);
      case GoalSay() when goalSay != null:
        return goalSay(_that.said);
      case GoalEndedEvent() when goalEnded != null:
        return goalEnded(_that.ended);
      case ApprovalPending() when approvalPending != null:
        return approvalPending(_that.approval);
      case ApprovalResolvedEvent() when approvalResolved != null:
        return approvalResolved(_that.resolved);
      case QuestionPending() when questionPending != null:
        return questionPending(_that.question);
      case QuestionResolvedEvent() when questionResolved != null:
        return questionResolved(_that.resolved);
      case FolderUpdated() when folderUpdated != null:
        return folderUpdated(_that.folder);
      case FolderRemoved() when folderRemoved != null:
        return folderRemoved(_that.folder);
      case WorktreeUpdated() when worktreeUpdated != null:
        return worktreeUpdated(_that.worktree);
      case WorktreeRemoved() when worktreeRemoved != null:
        return worktreeRemoved(_that.worktree);
      case ParkedUpdated() when parkedUpdated != null:
        return parkedUpdated(_that.parked);
      case ParkedRemoved() when parkedRemoved != null:
        return parkedRemoved(_that.parked);
      case AgentDialogOpenedEvent() when agentDialogOpened != null:
        return agentDialogOpened(_that.opened);
      case AgentDialogResolvedEvent() when agentDialogResolved != null:
        return agentDialogResolved(_that.resolved);
      case AgentStalledEvent() when agentStalled != null:
        return agentStalled(_that.stalled);
      case SysopNotifyEvent() when sysopNotify != null:
        return sysopNotify(_that.notify);
      case BoxThemeEvent() when boxTheme != null:
        return boxTheme(_that.changed);
      case UnknownEvent() when unknown != null:
        return unknown(_that.type, _that.data);
      case _:
        return orElse();
    }
  }

  /// A `switch`-like method, using callbacks.
  ///
  /// As opposed to `map`, this offers destructuring.
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case Subclass2(:final field2):
  ///     return ...;
  /// }
  /// ```

  @optionalTypeArgs
  TResult when<TResult extends Object?>({
    required TResult Function(Agent agent) agentAdded,
    required TResult Function(Agent agent) agentUpdated,
    required TResult Function(AgentStatus status) agentStatus,
    required TResult Function(AgentRef agent) agentRemoved,
    required TResult Function(SysopStatus status) sysopState,
    required TResult Function(Goal goal) goalCreated,
    required TResult Function(GoalRef goal) goalStarted,
    required TResult Function(Step step) goalStep,
    required TResult Function(GoalSaid said) goalSay,
    required TResult Function(GoalEnded ended) goalEnded,
    required TResult Function(Approval approval) approvalPending,
    required TResult Function(ApprovalResolved resolved) approvalResolved,
    required TResult Function(Question question) questionPending,
    required TResult Function(QuestionResolved resolved) questionResolved,
    required TResult Function(Folder folder) folderUpdated,
    required TResult Function(FolderRef folder) folderRemoved,
    required TResult Function(Worktree worktree) worktreeUpdated,
    required TResult Function(WorktreeRef worktree) worktreeRemoved,
    required TResult Function(Parked parked) parkedUpdated,
    required TResult Function(ParkedRef parked) parkedRemoved,
    required TResult Function(AgentDialogOpened opened) agentDialogOpened,
    required TResult Function(AgentDialogResolved resolved) agentDialogResolved,
    required TResult Function(AgentStalled stalled) agentStalled,
    required TResult Function(SysopNotify notify) sysopNotify,
    required TResult Function(BoxThemeChanged changed) boxTheme,
    required TResult Function(String type, Map<String, Object?> data) unknown,
  }) {
    final _that = this;
    switch (_that) {
      case AgentAdded():
        return agentAdded(_that.agent);
      case AgentUpdated():
        return agentUpdated(_that.agent);
      case AgentStatusChanged():
        return agentStatus(_that.status);
      case AgentRemoved():
        return agentRemoved(_that.agent);
      case SysopStateChanged():
        return sysopState(_that.status);
      case GoalCreated():
        return goalCreated(_that.goal);
      case GoalStarted():
        return goalStarted(_that.goal);
      case GoalStepped():
        return goalStep(_that.step);
      case GoalSay():
        return goalSay(_that.said);
      case GoalEndedEvent():
        return goalEnded(_that.ended);
      case ApprovalPending():
        return approvalPending(_that.approval);
      case ApprovalResolvedEvent():
        return approvalResolved(_that.resolved);
      case QuestionPending():
        return questionPending(_that.question);
      case QuestionResolvedEvent():
        return questionResolved(_that.resolved);
      case FolderUpdated():
        return folderUpdated(_that.folder);
      case FolderRemoved():
        return folderRemoved(_that.folder);
      case WorktreeUpdated():
        return worktreeUpdated(_that.worktree);
      case WorktreeRemoved():
        return worktreeRemoved(_that.worktree);
      case ParkedUpdated():
        return parkedUpdated(_that.parked);
      case ParkedRemoved():
        return parkedRemoved(_that.parked);
      case AgentDialogOpenedEvent():
        return agentDialogOpened(_that.opened);
      case AgentDialogResolvedEvent():
        return agentDialogResolved(_that.resolved);
      case AgentStalledEvent():
        return agentStalled(_that.stalled);
      case SysopNotifyEvent():
        return sysopNotify(_that.notify);
      case BoxThemeEvent():
        return boxTheme(_that.changed);
      case UnknownEvent():
        return unknown(_that.type, _that.data);
    }
  }

  /// A variant of `when` that fallback to returning `null`
  ///
  /// It is equivalent to doing:
  /// ```dart
  /// switch (sealedClass) {
  ///   case Subclass(:final field):
  ///     return ...;
  ///   case _:
  ///     return null;
  /// }
  /// ```

  @optionalTypeArgs
  TResult? whenOrNull<TResult extends Object?>({
    TResult? Function(Agent agent)? agentAdded,
    TResult? Function(Agent agent)? agentUpdated,
    TResult? Function(AgentStatus status)? agentStatus,
    TResult? Function(AgentRef agent)? agentRemoved,
    TResult? Function(SysopStatus status)? sysopState,
    TResult? Function(Goal goal)? goalCreated,
    TResult? Function(GoalRef goal)? goalStarted,
    TResult? Function(Step step)? goalStep,
    TResult? Function(GoalSaid said)? goalSay,
    TResult? Function(GoalEnded ended)? goalEnded,
    TResult? Function(Approval approval)? approvalPending,
    TResult? Function(ApprovalResolved resolved)? approvalResolved,
    TResult? Function(Question question)? questionPending,
    TResult? Function(QuestionResolved resolved)? questionResolved,
    TResult? Function(Folder folder)? folderUpdated,
    TResult? Function(FolderRef folder)? folderRemoved,
    TResult? Function(Worktree worktree)? worktreeUpdated,
    TResult? Function(WorktreeRef worktree)? worktreeRemoved,
    TResult? Function(Parked parked)? parkedUpdated,
    TResult? Function(ParkedRef parked)? parkedRemoved,
    TResult? Function(AgentDialogOpened opened)? agentDialogOpened,
    TResult? Function(AgentDialogResolved resolved)? agentDialogResolved,
    TResult? Function(AgentStalled stalled)? agentStalled,
    TResult? Function(SysopNotify notify)? sysopNotify,
    TResult? Function(BoxThemeChanged changed)? boxTheme,
    TResult? Function(String type, Map<String, Object?> data)? unknown,
  }) {
    final _that = this;
    switch (_that) {
      case AgentAdded() when agentAdded != null:
        return agentAdded(_that.agent);
      case AgentUpdated() when agentUpdated != null:
        return agentUpdated(_that.agent);
      case AgentStatusChanged() when agentStatus != null:
        return agentStatus(_that.status);
      case AgentRemoved() when agentRemoved != null:
        return agentRemoved(_that.agent);
      case SysopStateChanged() when sysopState != null:
        return sysopState(_that.status);
      case GoalCreated() when goalCreated != null:
        return goalCreated(_that.goal);
      case GoalStarted() when goalStarted != null:
        return goalStarted(_that.goal);
      case GoalStepped() when goalStep != null:
        return goalStep(_that.step);
      case GoalSay() when goalSay != null:
        return goalSay(_that.said);
      case GoalEndedEvent() when goalEnded != null:
        return goalEnded(_that.ended);
      case ApprovalPending() when approvalPending != null:
        return approvalPending(_that.approval);
      case ApprovalResolvedEvent() when approvalResolved != null:
        return approvalResolved(_that.resolved);
      case QuestionPending() when questionPending != null:
        return questionPending(_that.question);
      case QuestionResolvedEvent() when questionResolved != null:
        return questionResolved(_that.resolved);
      case FolderUpdated() when folderUpdated != null:
        return folderUpdated(_that.folder);
      case FolderRemoved() when folderRemoved != null:
        return folderRemoved(_that.folder);
      case WorktreeUpdated() when worktreeUpdated != null:
        return worktreeUpdated(_that.worktree);
      case WorktreeRemoved() when worktreeRemoved != null:
        return worktreeRemoved(_that.worktree);
      case ParkedUpdated() when parkedUpdated != null:
        return parkedUpdated(_that.parked);
      case ParkedRemoved() when parkedRemoved != null:
        return parkedRemoved(_that.parked);
      case AgentDialogOpenedEvent() when agentDialogOpened != null:
        return agentDialogOpened(_that.opened);
      case AgentDialogResolvedEvent() when agentDialogResolved != null:
        return agentDialogResolved(_that.resolved);
      case AgentStalledEvent() when agentStalled != null:
        return agentStalled(_that.stalled);
      case SysopNotifyEvent() when sysopNotify != null:
        return sysopNotify(_that.notify);
      case BoxThemeEvent() when boxTheme != null:
        return boxTheme(_that.changed);
      case UnknownEvent() when unknown != null:
        return unknown(_that.type, _that.data);
      case _:
        return null;
    }
  }
}

/// @nodoc

class AgentAdded extends EventData {
  const AgentAdded(this.agent) : super._();

  final Agent agent;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentAddedCopyWith<AgentAdded> get copyWith => _$AgentAddedCopyWithImpl<AgentAdded>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AgentAdded &&
            (identical(other.agent, agent) || other.agent == agent));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, agent);
  }

  @override
  String toString() {
    return 'EventData.agentAdded(agent: $agent)';
  }
}

/// @nodoc
abstract mixin class $AgentAddedCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $AgentAddedCopyWith(AgentAdded value, $Res Function(AgentAdded) _then) = _$AgentAddedCopyWithImpl;
  @useResult
  $Res call({Agent agent});

  $AgentCopyWith<$Res> get agent;
}

/// @nodoc
class _$AgentAddedCopyWithImpl<$Res> implements $AgentAddedCopyWith<$Res> {
  _$AgentAddedCopyWithImpl(this._self, this._then);

  final AgentAdded _self;
  final $Res Function(AgentAdded) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? agent = null}) {
    return _then(
      AgentAdded(
        null == agent
            ? _self.agent
            : agent // ignore: cast_nullable_to_non_nullable
                  as Agent,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AgentCopyWith<$Res> get agent {
    return $AgentCopyWith<$Res>(_self.agent, (value) {
      return _then(_self.copyWith(agent: value));
    });
  }
}

/// @nodoc

class AgentUpdated extends EventData {
  const AgentUpdated(this.agent) : super._();

  final Agent agent;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentUpdatedCopyWith<AgentUpdated> get copyWith => _$AgentUpdatedCopyWithImpl<AgentUpdated>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AgentUpdated &&
            (identical(other.agent, agent) || other.agent == agent));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, agent);
  }

  @override
  String toString() {
    return 'EventData.agentUpdated(agent: $agent)';
  }
}

/// @nodoc
abstract mixin class $AgentUpdatedCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $AgentUpdatedCopyWith(AgentUpdated value, $Res Function(AgentUpdated) _then) = _$AgentUpdatedCopyWithImpl;
  @useResult
  $Res call({Agent agent});

  $AgentCopyWith<$Res> get agent;
}

/// @nodoc
class _$AgentUpdatedCopyWithImpl<$Res> implements $AgentUpdatedCopyWith<$Res> {
  _$AgentUpdatedCopyWithImpl(this._self, this._then);

  final AgentUpdated _self;
  final $Res Function(AgentUpdated) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? agent = null}) {
    return _then(
      AgentUpdated(
        null == agent
            ? _self.agent
            : agent // ignore: cast_nullable_to_non_nullable
                  as Agent,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AgentCopyWith<$Res> get agent {
    return $AgentCopyWith<$Res>(_self.agent, (value) {
      return _then(_self.copyWith(agent: value));
    });
  }
}

/// @nodoc

class AgentStatusChanged extends EventData {
  const AgentStatusChanged(this.status) : super._();

  final AgentStatus status;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentStatusChangedCopyWith<AgentStatusChanged> get copyWith =>
      _$AgentStatusChangedCopyWithImpl<AgentStatusChanged>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AgentStatusChanged &&
            (identical(other.status, status) || other.status == status));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, status);
  }

  @override
  String toString() {
    return 'EventData.agentStatus(status: $status)';
  }
}

/// @nodoc
abstract mixin class $AgentStatusChangedCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $AgentStatusChangedCopyWith(AgentStatusChanged value, $Res Function(AgentStatusChanged) _then) =
      _$AgentStatusChangedCopyWithImpl;
  @useResult
  $Res call({AgentStatus status});

  $AgentStatusCopyWith<$Res> get status;
}

/// @nodoc
class _$AgentStatusChangedCopyWithImpl<$Res> implements $AgentStatusChangedCopyWith<$Res> {
  _$AgentStatusChangedCopyWithImpl(this._self, this._then);

  final AgentStatusChanged _self;
  final $Res Function(AgentStatusChanged) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? status = null}) {
    return _then(
      AgentStatusChanged(
        null == status
            ? _self.status
            : status // ignore: cast_nullable_to_non_nullable
                  as AgentStatus,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AgentStatusCopyWith<$Res> get status {
    return $AgentStatusCopyWith<$Res>(_self.status, (value) {
      return _then(_self.copyWith(status: value));
    });
  }
}

/// @nodoc

class AgentRemoved extends EventData {
  const AgentRemoved(this.agent) : super._();

  final AgentRef agent;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentRemovedCopyWith<AgentRemoved> get copyWith => _$AgentRemovedCopyWithImpl<AgentRemoved>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AgentRemoved &&
            (identical(other.agent, agent) || other.agent == agent));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, agent);
  }

  @override
  String toString() {
    return 'EventData.agentRemoved(agent: $agent)';
  }
}

/// @nodoc
abstract mixin class $AgentRemovedCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $AgentRemovedCopyWith(AgentRemoved value, $Res Function(AgentRemoved) _then) = _$AgentRemovedCopyWithImpl;
  @useResult
  $Res call({AgentRef agent});

  $AgentRefCopyWith<$Res> get agent;
}

/// @nodoc
class _$AgentRemovedCopyWithImpl<$Res> implements $AgentRemovedCopyWith<$Res> {
  _$AgentRemovedCopyWithImpl(this._self, this._then);

  final AgentRemoved _self;
  final $Res Function(AgentRemoved) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? agent = null}) {
    return _then(
      AgentRemoved(
        null == agent
            ? _self.agent
            : agent // ignore: cast_nullable_to_non_nullable
                  as AgentRef,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AgentRefCopyWith<$Res> get agent {
    return $AgentRefCopyWith<$Res>(_self.agent, (value) {
      return _then(_self.copyWith(agent: value));
    });
  }
}

/// @nodoc

class SysopStateChanged extends EventData {
  const SysopStateChanged(this.status) : super._();

  final SysopStatus status;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $SysopStateChangedCopyWith<SysopStateChanged> get copyWith =>
      _$SysopStateChangedCopyWithImpl<SysopStateChanged>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is SysopStateChanged &&
            (identical(other.status, status) || other.status == status));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, status);
  }

  @override
  String toString() {
    return 'EventData.sysopState(status: $status)';
  }
}

/// @nodoc
abstract mixin class $SysopStateChangedCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $SysopStateChangedCopyWith(SysopStateChanged value, $Res Function(SysopStateChanged) _then) =
      _$SysopStateChangedCopyWithImpl;
  @useResult
  $Res call({SysopStatus status});

  $SysopStatusCopyWith<$Res> get status;
}

/// @nodoc
class _$SysopStateChangedCopyWithImpl<$Res> implements $SysopStateChangedCopyWith<$Res> {
  _$SysopStateChangedCopyWithImpl(this._self, this._then);

  final SysopStateChanged _self;
  final $Res Function(SysopStateChanged) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? status = null}) {
    return _then(
      SysopStateChanged(
        null == status
            ? _self.status
            : status // ignore: cast_nullable_to_non_nullable
                  as SysopStatus,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $SysopStatusCopyWith<$Res> get status {
    return $SysopStatusCopyWith<$Res>(_self.status, (value) {
      return _then(_self.copyWith(status: value));
    });
  }
}

/// @nodoc

class GoalCreated extends EventData {
  const GoalCreated(this.goal) : super._();

  final Goal goal;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $GoalCreatedCopyWith<GoalCreated> get copyWith => _$GoalCreatedCopyWithImpl<GoalCreated>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is GoalCreated &&
            (identical(other.goal, goal) || other.goal == goal));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, goal);
  }

  @override
  String toString() {
    return 'EventData.goalCreated(goal: $goal)';
  }
}

/// @nodoc
abstract mixin class $GoalCreatedCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $GoalCreatedCopyWith(GoalCreated value, $Res Function(GoalCreated) _then) = _$GoalCreatedCopyWithImpl;
  @useResult
  $Res call({Goal goal});

  $GoalCopyWith<$Res> get goal;
}

/// @nodoc
class _$GoalCreatedCopyWithImpl<$Res> implements $GoalCreatedCopyWith<$Res> {
  _$GoalCreatedCopyWithImpl(this._self, this._then);

  final GoalCreated _self;
  final $Res Function(GoalCreated) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? goal = null}) {
    return _then(
      GoalCreated(
        null == goal
            ? _self.goal
            : goal // ignore: cast_nullable_to_non_nullable
                  as Goal,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $GoalCopyWith<$Res> get goal {
    return $GoalCopyWith<$Res>(_self.goal, (value) {
      return _then(_self.copyWith(goal: value));
    });
  }
}

/// @nodoc

class GoalStarted extends EventData {
  const GoalStarted(this.goal) : super._();

  final GoalRef goal;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $GoalStartedCopyWith<GoalStarted> get copyWith => _$GoalStartedCopyWithImpl<GoalStarted>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is GoalStarted &&
            (identical(other.goal, goal) || other.goal == goal));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, goal);
  }

  @override
  String toString() {
    return 'EventData.goalStarted(goal: $goal)';
  }
}

/// @nodoc
abstract mixin class $GoalStartedCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $GoalStartedCopyWith(GoalStarted value, $Res Function(GoalStarted) _then) = _$GoalStartedCopyWithImpl;
  @useResult
  $Res call({GoalRef goal});

  $GoalRefCopyWith<$Res> get goal;
}

/// @nodoc
class _$GoalStartedCopyWithImpl<$Res> implements $GoalStartedCopyWith<$Res> {
  _$GoalStartedCopyWithImpl(this._self, this._then);

  final GoalStarted _self;
  final $Res Function(GoalStarted) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? goal = null}) {
    return _then(
      GoalStarted(
        null == goal
            ? _self.goal
            : goal // ignore: cast_nullable_to_non_nullable
                  as GoalRef,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $GoalRefCopyWith<$Res> get goal {
    return $GoalRefCopyWith<$Res>(_self.goal, (value) {
      return _then(_self.copyWith(goal: value));
    });
  }
}

/// @nodoc

class GoalStepped extends EventData {
  const GoalStepped(this.step) : super._();

  final Step step;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $GoalSteppedCopyWith<GoalStepped> get copyWith => _$GoalSteppedCopyWithImpl<GoalStepped>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is GoalStepped &&
            (identical(other.step, step) || other.step == step));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, step);
  }

  @override
  String toString() {
    return 'EventData.goalStep(step: $step)';
  }
}

/// @nodoc
abstract mixin class $GoalSteppedCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $GoalSteppedCopyWith(GoalStepped value, $Res Function(GoalStepped) _then) = _$GoalSteppedCopyWithImpl;
  @useResult
  $Res call({Step step});

  $StepCopyWith<$Res> get step;
}

/// @nodoc
class _$GoalSteppedCopyWithImpl<$Res> implements $GoalSteppedCopyWith<$Res> {
  _$GoalSteppedCopyWithImpl(this._self, this._then);

  final GoalStepped _self;
  final $Res Function(GoalStepped) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? step = null}) {
    return _then(
      GoalStepped(
        null == step
            ? _self.step
            : step // ignore: cast_nullable_to_non_nullable
                  as Step,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $StepCopyWith<$Res> get step {
    return $StepCopyWith<$Res>(_self.step, (value) {
      return _then(_self.copyWith(step: value));
    });
  }
}

/// @nodoc

class GoalSay extends EventData {
  const GoalSay(this.said) : super._();

  final GoalSaid said;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $GoalSayCopyWith<GoalSay> get copyWith => _$GoalSayCopyWithImpl<GoalSay>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType && other is GoalSay && (identical(other.said, said) || other.said == said));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, said);
  }

  @override
  String toString() {
    return 'EventData.goalSay(said: $said)';
  }
}

/// @nodoc
abstract mixin class $GoalSayCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $GoalSayCopyWith(GoalSay value, $Res Function(GoalSay) _then) = _$GoalSayCopyWithImpl;
  @useResult
  $Res call({GoalSaid said});

  $GoalSaidCopyWith<$Res> get said;
}

/// @nodoc
class _$GoalSayCopyWithImpl<$Res> implements $GoalSayCopyWith<$Res> {
  _$GoalSayCopyWithImpl(this._self, this._then);

  final GoalSay _self;
  final $Res Function(GoalSay) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? said = null}) {
    return _then(
      GoalSay(
        null == said
            ? _self.said
            : said // ignore: cast_nullable_to_non_nullable
                  as GoalSaid,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $GoalSaidCopyWith<$Res> get said {
    return $GoalSaidCopyWith<$Res>(_self.said, (value) {
      return _then(_self.copyWith(said: value));
    });
  }
}

/// @nodoc

class GoalEndedEvent extends EventData {
  const GoalEndedEvent(this.ended) : super._();

  final GoalEnded ended;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $GoalEndedEventCopyWith<GoalEndedEvent> get copyWith =>
      _$GoalEndedEventCopyWithImpl<GoalEndedEvent>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is GoalEndedEvent &&
            (identical(other.ended, ended) || other.ended == ended));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, ended);
  }

  @override
  String toString() {
    return 'EventData.goalEnded(ended: $ended)';
  }
}

/// @nodoc
abstract mixin class $GoalEndedEventCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $GoalEndedEventCopyWith(GoalEndedEvent value, $Res Function(GoalEndedEvent) _then) =
      _$GoalEndedEventCopyWithImpl;
  @useResult
  $Res call({GoalEnded ended});

  $GoalEndedCopyWith<$Res> get ended;
}

/// @nodoc
class _$GoalEndedEventCopyWithImpl<$Res> implements $GoalEndedEventCopyWith<$Res> {
  _$GoalEndedEventCopyWithImpl(this._self, this._then);

  final GoalEndedEvent _self;
  final $Res Function(GoalEndedEvent) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? ended = null}) {
    return _then(
      GoalEndedEvent(
        null == ended
            ? _self.ended
            : ended // ignore: cast_nullable_to_non_nullable
                  as GoalEnded,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $GoalEndedCopyWith<$Res> get ended {
    return $GoalEndedCopyWith<$Res>(_self.ended, (value) {
      return _then(_self.copyWith(ended: value));
    });
  }
}

/// @nodoc

class ApprovalPending extends EventData {
  const ApprovalPending(this.approval) : super._();

  final Approval approval;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ApprovalPendingCopyWith<ApprovalPending> get copyWith =>
      _$ApprovalPendingCopyWithImpl<ApprovalPending>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ApprovalPending &&
            (identical(other.approval, approval) || other.approval == approval));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, approval);
  }

  @override
  String toString() {
    return 'EventData.approvalPending(approval: $approval)';
  }
}

/// @nodoc
abstract mixin class $ApprovalPendingCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $ApprovalPendingCopyWith(ApprovalPending value, $Res Function(ApprovalPending) _then) =
      _$ApprovalPendingCopyWithImpl;
  @useResult
  $Res call({Approval approval});

  $ApprovalCopyWith<$Res> get approval;
}

/// @nodoc
class _$ApprovalPendingCopyWithImpl<$Res> implements $ApprovalPendingCopyWith<$Res> {
  _$ApprovalPendingCopyWithImpl(this._self, this._then);

  final ApprovalPending _self;
  final $Res Function(ApprovalPending) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? approval = null}) {
    return _then(
      ApprovalPending(
        null == approval
            ? _self.approval
            : approval // ignore: cast_nullable_to_non_nullable
                  as Approval,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $ApprovalCopyWith<$Res> get approval {
    return $ApprovalCopyWith<$Res>(_self.approval, (value) {
      return _then(_self.copyWith(approval: value));
    });
  }
}

/// @nodoc

class ApprovalResolvedEvent extends EventData {
  const ApprovalResolvedEvent(this.resolved) : super._();

  final ApprovalResolved resolved;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ApprovalResolvedEventCopyWith<ApprovalResolvedEvent> get copyWith =>
      _$ApprovalResolvedEventCopyWithImpl<ApprovalResolvedEvent>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ApprovalResolvedEvent &&
            (identical(other.resolved, resolved) || other.resolved == resolved));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, resolved);
  }

  @override
  String toString() {
    return 'EventData.approvalResolved(resolved: $resolved)';
  }
}

/// @nodoc
abstract mixin class $ApprovalResolvedEventCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $ApprovalResolvedEventCopyWith(ApprovalResolvedEvent value, $Res Function(ApprovalResolvedEvent) _then) =
      _$ApprovalResolvedEventCopyWithImpl;
  @useResult
  $Res call({ApprovalResolved resolved});

  $ApprovalResolvedCopyWith<$Res> get resolved;
}

/// @nodoc
class _$ApprovalResolvedEventCopyWithImpl<$Res> implements $ApprovalResolvedEventCopyWith<$Res> {
  _$ApprovalResolvedEventCopyWithImpl(this._self, this._then);

  final ApprovalResolvedEvent _self;
  final $Res Function(ApprovalResolvedEvent) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? resolved = null}) {
    return _then(
      ApprovalResolvedEvent(
        null == resolved
            ? _self.resolved
            : resolved // ignore: cast_nullable_to_non_nullable
                  as ApprovalResolved,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $ApprovalResolvedCopyWith<$Res> get resolved {
    return $ApprovalResolvedCopyWith<$Res>(_self.resolved, (value) {
      return _then(_self.copyWith(resolved: value));
    });
  }
}

/// @nodoc

class QuestionPending extends EventData {
  const QuestionPending(this.question) : super._();

  final Question question;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $QuestionPendingCopyWith<QuestionPending> get copyWith =>
      _$QuestionPendingCopyWithImpl<QuestionPending>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is QuestionPending &&
            (identical(other.question, question) || other.question == question));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, question);
  }

  @override
  String toString() {
    return 'EventData.questionPending(question: $question)';
  }
}

/// @nodoc
abstract mixin class $QuestionPendingCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $QuestionPendingCopyWith(QuestionPending value, $Res Function(QuestionPending) _then) =
      _$QuestionPendingCopyWithImpl;
  @useResult
  $Res call({Question question});

  $QuestionCopyWith<$Res> get question;
}

/// @nodoc
class _$QuestionPendingCopyWithImpl<$Res> implements $QuestionPendingCopyWith<$Res> {
  _$QuestionPendingCopyWithImpl(this._self, this._then);

  final QuestionPending _self;
  final $Res Function(QuestionPending) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? question = null}) {
    return _then(
      QuestionPending(
        null == question
            ? _self.question
            : question // ignore: cast_nullable_to_non_nullable
                  as Question,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $QuestionCopyWith<$Res> get question {
    return $QuestionCopyWith<$Res>(_self.question, (value) {
      return _then(_self.copyWith(question: value));
    });
  }
}

/// @nodoc

class QuestionResolvedEvent extends EventData {
  const QuestionResolvedEvent(this.resolved) : super._();

  final QuestionResolved resolved;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $QuestionResolvedEventCopyWith<QuestionResolvedEvent> get copyWith =>
      _$QuestionResolvedEventCopyWithImpl<QuestionResolvedEvent>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is QuestionResolvedEvent &&
            (identical(other.resolved, resolved) || other.resolved == resolved));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, resolved);
  }

  @override
  String toString() {
    return 'EventData.questionResolved(resolved: $resolved)';
  }
}

/// @nodoc
abstract mixin class $QuestionResolvedEventCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $QuestionResolvedEventCopyWith(QuestionResolvedEvent value, $Res Function(QuestionResolvedEvent) _then) =
      _$QuestionResolvedEventCopyWithImpl;
  @useResult
  $Res call({QuestionResolved resolved});

  $QuestionResolvedCopyWith<$Res> get resolved;
}

/// @nodoc
class _$QuestionResolvedEventCopyWithImpl<$Res> implements $QuestionResolvedEventCopyWith<$Res> {
  _$QuestionResolvedEventCopyWithImpl(this._self, this._then);

  final QuestionResolvedEvent _self;
  final $Res Function(QuestionResolvedEvent) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? resolved = null}) {
    return _then(
      QuestionResolvedEvent(
        null == resolved
            ? _self.resolved
            : resolved // ignore: cast_nullable_to_non_nullable
                  as QuestionResolved,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $QuestionResolvedCopyWith<$Res> get resolved {
    return $QuestionResolvedCopyWith<$Res>(_self.resolved, (value) {
      return _then(_self.copyWith(resolved: value));
    });
  }
}

/// @nodoc

class FolderUpdated extends EventData {
  const FolderUpdated(this.folder) : super._();

  final Folder folder;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $FolderUpdatedCopyWith<FolderUpdated> get copyWith => _$FolderUpdatedCopyWithImpl<FolderUpdated>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is FolderUpdated &&
            (identical(other.folder, folder) || other.folder == folder));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, folder);
  }

  @override
  String toString() {
    return 'EventData.folderUpdated(folder: $folder)';
  }
}

/// @nodoc
abstract mixin class $FolderUpdatedCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $FolderUpdatedCopyWith(FolderUpdated value, $Res Function(FolderUpdated) _then) = _$FolderUpdatedCopyWithImpl;
  @useResult
  $Res call({Folder folder});

  $FolderCopyWith<$Res> get folder;
}

/// @nodoc
class _$FolderUpdatedCopyWithImpl<$Res> implements $FolderUpdatedCopyWith<$Res> {
  _$FolderUpdatedCopyWithImpl(this._self, this._then);

  final FolderUpdated _self;
  final $Res Function(FolderUpdated) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? folder = null}) {
    return _then(
      FolderUpdated(
        null == folder
            ? _self.folder
            : folder // ignore: cast_nullable_to_non_nullable
                  as Folder,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $FolderCopyWith<$Res> get folder {
    return $FolderCopyWith<$Res>(_self.folder, (value) {
      return _then(_self.copyWith(folder: value));
    });
  }
}

/// @nodoc

class FolderRemoved extends EventData {
  const FolderRemoved(this.folder) : super._();

  final FolderRef folder;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $FolderRemovedCopyWith<FolderRemoved> get copyWith => _$FolderRemovedCopyWithImpl<FolderRemoved>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is FolderRemoved &&
            (identical(other.folder, folder) || other.folder == folder));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, folder);
  }

  @override
  String toString() {
    return 'EventData.folderRemoved(folder: $folder)';
  }
}

/// @nodoc
abstract mixin class $FolderRemovedCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $FolderRemovedCopyWith(FolderRemoved value, $Res Function(FolderRemoved) _then) = _$FolderRemovedCopyWithImpl;
  @useResult
  $Res call({FolderRef folder});

  $FolderRefCopyWith<$Res> get folder;
}

/// @nodoc
class _$FolderRemovedCopyWithImpl<$Res> implements $FolderRemovedCopyWith<$Res> {
  _$FolderRemovedCopyWithImpl(this._self, this._then);

  final FolderRemoved _self;
  final $Res Function(FolderRemoved) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? folder = null}) {
    return _then(
      FolderRemoved(
        null == folder
            ? _self.folder
            : folder // ignore: cast_nullable_to_non_nullable
                  as FolderRef,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $FolderRefCopyWith<$Res> get folder {
    return $FolderRefCopyWith<$Res>(_self.folder, (value) {
      return _then(_self.copyWith(folder: value));
    });
  }
}

/// @nodoc

class WorktreeUpdated extends EventData {
  const WorktreeUpdated(this.worktree) : super._();

  final Worktree worktree;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $WorktreeUpdatedCopyWith<WorktreeUpdated> get copyWith =>
      _$WorktreeUpdatedCopyWithImpl<WorktreeUpdated>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is WorktreeUpdated &&
            (identical(other.worktree, worktree) || other.worktree == worktree));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, worktree);
  }

  @override
  String toString() {
    return 'EventData.worktreeUpdated(worktree: $worktree)';
  }
}

/// @nodoc
abstract mixin class $WorktreeUpdatedCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $WorktreeUpdatedCopyWith(WorktreeUpdated value, $Res Function(WorktreeUpdated) _then) =
      _$WorktreeUpdatedCopyWithImpl;
  @useResult
  $Res call({Worktree worktree});

  $WorktreeCopyWith<$Res> get worktree;
}

/// @nodoc
class _$WorktreeUpdatedCopyWithImpl<$Res> implements $WorktreeUpdatedCopyWith<$Res> {
  _$WorktreeUpdatedCopyWithImpl(this._self, this._then);

  final WorktreeUpdated _self;
  final $Res Function(WorktreeUpdated) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? worktree = null}) {
    return _then(
      WorktreeUpdated(
        null == worktree
            ? _self.worktree
            : worktree // ignore: cast_nullable_to_non_nullable
                  as Worktree,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $WorktreeCopyWith<$Res> get worktree {
    return $WorktreeCopyWith<$Res>(_self.worktree, (value) {
      return _then(_self.copyWith(worktree: value));
    });
  }
}

/// @nodoc

class WorktreeRemoved extends EventData {
  const WorktreeRemoved(this.worktree) : super._();

  final WorktreeRef worktree;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $WorktreeRemovedCopyWith<WorktreeRemoved> get copyWith =>
      _$WorktreeRemovedCopyWithImpl<WorktreeRemoved>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is WorktreeRemoved &&
            (identical(other.worktree, worktree) || other.worktree == worktree));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, worktree);
  }

  @override
  String toString() {
    return 'EventData.worktreeRemoved(worktree: $worktree)';
  }
}

/// @nodoc
abstract mixin class $WorktreeRemovedCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $WorktreeRemovedCopyWith(WorktreeRemoved value, $Res Function(WorktreeRemoved) _then) =
      _$WorktreeRemovedCopyWithImpl;
  @useResult
  $Res call({WorktreeRef worktree});

  $WorktreeRefCopyWith<$Res> get worktree;
}

/// @nodoc
class _$WorktreeRemovedCopyWithImpl<$Res> implements $WorktreeRemovedCopyWith<$Res> {
  _$WorktreeRemovedCopyWithImpl(this._self, this._then);

  final WorktreeRemoved _self;
  final $Res Function(WorktreeRemoved) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? worktree = null}) {
    return _then(
      WorktreeRemoved(
        null == worktree
            ? _self.worktree
            : worktree // ignore: cast_nullable_to_non_nullable
                  as WorktreeRef,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $WorktreeRefCopyWith<$Res> get worktree {
    return $WorktreeRefCopyWith<$Res>(_self.worktree, (value) {
      return _then(_self.copyWith(worktree: value));
    });
  }
}

/// @nodoc

class ParkedUpdated extends EventData {
  const ParkedUpdated(this.parked) : super._();

  final Parked parked;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ParkedUpdatedCopyWith<ParkedUpdated> get copyWith => _$ParkedUpdatedCopyWithImpl<ParkedUpdated>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ParkedUpdated &&
            (identical(other.parked, parked) || other.parked == parked));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, parked);
  }

  @override
  String toString() {
    return 'EventData.parkedUpdated(parked: $parked)';
  }
}

/// @nodoc
abstract mixin class $ParkedUpdatedCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $ParkedUpdatedCopyWith(ParkedUpdated value, $Res Function(ParkedUpdated) _then) = _$ParkedUpdatedCopyWithImpl;
  @useResult
  $Res call({Parked parked});

  $ParkedCopyWith<$Res> get parked;
}

/// @nodoc
class _$ParkedUpdatedCopyWithImpl<$Res> implements $ParkedUpdatedCopyWith<$Res> {
  _$ParkedUpdatedCopyWithImpl(this._self, this._then);

  final ParkedUpdated _self;
  final $Res Function(ParkedUpdated) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? parked = null}) {
    return _then(
      ParkedUpdated(
        null == parked
            ? _self.parked
            : parked // ignore: cast_nullable_to_non_nullable
                  as Parked,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $ParkedCopyWith<$Res> get parked {
    return $ParkedCopyWith<$Res>(_self.parked, (value) {
      return _then(_self.copyWith(parked: value));
    });
  }
}

/// @nodoc

class ParkedRemoved extends EventData {
  const ParkedRemoved(this.parked) : super._();

  final ParkedRef parked;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $ParkedRemovedCopyWith<ParkedRemoved> get copyWith => _$ParkedRemovedCopyWithImpl<ParkedRemoved>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is ParkedRemoved &&
            (identical(other.parked, parked) || other.parked == parked));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, parked);
  }

  @override
  String toString() {
    return 'EventData.parkedRemoved(parked: $parked)';
  }
}

/// @nodoc
abstract mixin class $ParkedRemovedCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $ParkedRemovedCopyWith(ParkedRemoved value, $Res Function(ParkedRemoved) _then) = _$ParkedRemovedCopyWithImpl;
  @useResult
  $Res call({ParkedRef parked});

  $ParkedRefCopyWith<$Res> get parked;
}

/// @nodoc
class _$ParkedRemovedCopyWithImpl<$Res> implements $ParkedRemovedCopyWith<$Res> {
  _$ParkedRemovedCopyWithImpl(this._self, this._then);

  final ParkedRemoved _self;
  final $Res Function(ParkedRemoved) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? parked = null}) {
    return _then(
      ParkedRemoved(
        null == parked
            ? _self.parked
            : parked // ignore: cast_nullable_to_non_nullable
                  as ParkedRef,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $ParkedRefCopyWith<$Res> get parked {
    return $ParkedRefCopyWith<$Res>(_self.parked, (value) {
      return _then(_self.copyWith(parked: value));
    });
  }
}

/// @nodoc

class AgentDialogOpenedEvent extends EventData {
  const AgentDialogOpenedEvent(this.opened) : super._();

  final AgentDialogOpened opened;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentDialogOpenedEventCopyWith<AgentDialogOpenedEvent> get copyWith =>
      _$AgentDialogOpenedEventCopyWithImpl<AgentDialogOpenedEvent>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AgentDialogOpenedEvent &&
            (identical(other.opened, opened) || other.opened == opened));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, opened);
  }

  @override
  String toString() {
    return 'EventData.agentDialogOpened(opened: $opened)';
  }
}

/// @nodoc
abstract mixin class $AgentDialogOpenedEventCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $AgentDialogOpenedEventCopyWith(AgentDialogOpenedEvent value, $Res Function(AgentDialogOpenedEvent) _then) =
      _$AgentDialogOpenedEventCopyWithImpl;
  @useResult
  $Res call({AgentDialogOpened opened});

  $AgentDialogOpenedCopyWith<$Res> get opened;
}

/// @nodoc
class _$AgentDialogOpenedEventCopyWithImpl<$Res> implements $AgentDialogOpenedEventCopyWith<$Res> {
  _$AgentDialogOpenedEventCopyWithImpl(this._self, this._then);

  final AgentDialogOpenedEvent _self;
  final $Res Function(AgentDialogOpenedEvent) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? opened = null}) {
    return _then(
      AgentDialogOpenedEvent(
        null == opened
            ? _self.opened
            : opened // ignore: cast_nullable_to_non_nullable
                  as AgentDialogOpened,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AgentDialogOpenedCopyWith<$Res> get opened {
    return $AgentDialogOpenedCopyWith<$Res>(_self.opened, (value) {
      return _then(_self.copyWith(opened: value));
    });
  }
}

/// @nodoc

class AgentDialogResolvedEvent extends EventData {
  const AgentDialogResolvedEvent(this.resolved) : super._();

  final AgentDialogResolved resolved;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentDialogResolvedEventCopyWith<AgentDialogResolvedEvent> get copyWith =>
      _$AgentDialogResolvedEventCopyWithImpl<AgentDialogResolvedEvent>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AgentDialogResolvedEvent &&
            (identical(other.resolved, resolved) || other.resolved == resolved));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, resolved);
  }

  @override
  String toString() {
    return 'EventData.agentDialogResolved(resolved: $resolved)';
  }
}

/// @nodoc
abstract mixin class $AgentDialogResolvedEventCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $AgentDialogResolvedEventCopyWith(
    AgentDialogResolvedEvent value,
    $Res Function(AgentDialogResolvedEvent) _then,
  ) = _$AgentDialogResolvedEventCopyWithImpl;
  @useResult
  $Res call({AgentDialogResolved resolved});

  $AgentDialogResolvedCopyWith<$Res> get resolved;
}

/// @nodoc
class _$AgentDialogResolvedEventCopyWithImpl<$Res> implements $AgentDialogResolvedEventCopyWith<$Res> {
  _$AgentDialogResolvedEventCopyWithImpl(this._self, this._then);

  final AgentDialogResolvedEvent _self;
  final $Res Function(AgentDialogResolvedEvent) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? resolved = null}) {
    return _then(
      AgentDialogResolvedEvent(
        null == resolved
            ? _self.resolved
            : resolved // ignore: cast_nullable_to_non_nullable
                  as AgentDialogResolved,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AgentDialogResolvedCopyWith<$Res> get resolved {
    return $AgentDialogResolvedCopyWith<$Res>(_self.resolved, (value) {
      return _then(_self.copyWith(resolved: value));
    });
  }
}

/// @nodoc

class AgentStalledEvent extends EventData {
  const AgentStalledEvent(this.stalled) : super._();

  final AgentStalled stalled;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $AgentStalledEventCopyWith<AgentStalledEvent> get copyWith =>
      _$AgentStalledEventCopyWithImpl<AgentStalledEvent>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is AgentStalledEvent &&
            (identical(other.stalled, stalled) || other.stalled == stalled));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, stalled);
  }

  @override
  String toString() {
    return 'EventData.agentStalled(stalled: $stalled)';
  }
}

/// @nodoc
abstract mixin class $AgentStalledEventCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $AgentStalledEventCopyWith(AgentStalledEvent value, $Res Function(AgentStalledEvent) _then) =
      _$AgentStalledEventCopyWithImpl;
  @useResult
  $Res call({AgentStalled stalled});

  $AgentStalledCopyWith<$Res> get stalled;
}

/// @nodoc
class _$AgentStalledEventCopyWithImpl<$Res> implements $AgentStalledEventCopyWith<$Res> {
  _$AgentStalledEventCopyWithImpl(this._self, this._then);

  final AgentStalledEvent _self;
  final $Res Function(AgentStalledEvent) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? stalled = null}) {
    return _then(
      AgentStalledEvent(
        null == stalled
            ? _self.stalled
            : stalled // ignore: cast_nullable_to_non_nullable
                  as AgentStalled,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $AgentStalledCopyWith<$Res> get stalled {
    return $AgentStalledCopyWith<$Res>(_self.stalled, (value) {
      return _then(_self.copyWith(stalled: value));
    });
  }
}

/// @nodoc

class SysopNotifyEvent extends EventData {
  const SysopNotifyEvent(this.notify) : super._();

  final SysopNotify notify;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $SysopNotifyEventCopyWith<SysopNotifyEvent> get copyWith =>
      _$SysopNotifyEventCopyWithImpl<SysopNotifyEvent>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is SysopNotifyEvent &&
            (identical(other.notify, notify) || other.notify == notify));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, notify);
  }

  @override
  String toString() {
    return 'EventData.sysopNotify(notify: $notify)';
  }
}

/// @nodoc
abstract mixin class $SysopNotifyEventCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $SysopNotifyEventCopyWith(SysopNotifyEvent value, $Res Function(SysopNotifyEvent) _then) =
      _$SysopNotifyEventCopyWithImpl;
  @useResult
  $Res call({SysopNotify notify});

  $SysopNotifyCopyWith<$Res> get notify;
}

/// @nodoc
class _$SysopNotifyEventCopyWithImpl<$Res> implements $SysopNotifyEventCopyWith<$Res> {
  _$SysopNotifyEventCopyWithImpl(this._self, this._then);

  final SysopNotifyEvent _self;
  final $Res Function(SysopNotifyEvent) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? notify = null}) {
    return _then(
      SysopNotifyEvent(
        null == notify
            ? _self.notify
            : notify // ignore: cast_nullable_to_non_nullable
                  as SysopNotify,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $SysopNotifyCopyWith<$Res> get notify {
    return $SysopNotifyCopyWith<$Res>(_self.notify, (value) {
      return _then(_self.copyWith(notify: value));
    });
  }
}

/// @nodoc

class BoxThemeEvent extends EventData {
  const BoxThemeEvent(this.changed) : super._();

  final BoxThemeChanged changed;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $BoxThemeEventCopyWith<BoxThemeEvent> get copyWith => _$BoxThemeEventCopyWithImpl<BoxThemeEvent>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is BoxThemeEvent &&
            (identical(other.changed, changed) || other.changed == changed));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, changed);
  }

  @override
  String toString() {
    return 'EventData.boxTheme(changed: $changed)';
  }
}

/// @nodoc
abstract mixin class $BoxThemeEventCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $BoxThemeEventCopyWith(BoxThemeEvent value, $Res Function(BoxThemeEvent) _then) = _$BoxThemeEventCopyWithImpl;
  @useResult
  $Res call({BoxThemeChanged changed});

  $BoxThemeChangedCopyWith<$Res> get changed;
}

/// @nodoc
class _$BoxThemeEventCopyWithImpl<$Res> implements $BoxThemeEventCopyWith<$Res> {
  _$BoxThemeEventCopyWithImpl(this._self, this._then);

  final BoxThemeEvent _self;
  final $Res Function(BoxThemeEvent) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? changed = null}) {
    return _then(
      BoxThemeEvent(
        null == changed
            ? _self.changed
            : changed // ignore: cast_nullable_to_non_nullable
                  as BoxThemeChanged,
      ),
    );
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @override
  @pragma('vm:prefer-inline')
  $BoxThemeChangedCopyWith<$Res> get changed {
    return $BoxThemeChangedCopyWith<$Res>(_self.changed, (value) {
      return _then(_self.copyWith(changed: value));
    });
  }
}

/// @nodoc

class UnknownEvent extends EventData {
  const UnknownEvent(this.type, Map<String, Object?> data) : _data = data, super._();

  final String type;
  final Map<String, Object?> _data;
  Map<String, Object?> get data {
    if (_data is EqualUnmodifiableMapView) return _data;
    // ignore: implicit_dynamic_type
    return EqualUnmodifiableMapView(_data);
  }

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @JsonKey(includeFromJson: false, includeToJson: false)
  @pragma('vm:prefer-inline')
  $UnknownEventCopyWith<UnknownEvent> get copyWith => _$UnknownEventCopyWithImpl<UnknownEvent>(this, _$identity);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other.runtimeType == runtimeType &&
            other is UnknownEvent &&
            (identical(other.type, type) || other.type == type) &&
            const DeepCollectionEquality().equals(other.data, _data));
  }

  @override
  int get hashCode {
    return Object.hash(runtimeType, type, const DeepCollectionEquality().hash(_data));
  }

  @override
  String toString() {
    return 'EventData.unknown(type: $type, data: $data)';
  }
}

/// @nodoc
abstract mixin class $UnknownEventCopyWith<$Res> implements $EventDataCopyWith<$Res> {
  factory $UnknownEventCopyWith(UnknownEvent value, $Res Function(UnknownEvent) _then) = _$UnknownEventCopyWithImpl;
  @useResult
  $Res call({String type, Map<String, Object?> data});
}

/// @nodoc
class _$UnknownEventCopyWithImpl<$Res> implements $UnknownEventCopyWith<$Res> {
  _$UnknownEventCopyWithImpl(this._self, this._then);

  final UnknownEvent _self;
  final $Res Function(UnknownEvent) _then;

  /// Create a copy of EventData
  /// with the given fields replaced by the non-null parameter values.
  @pragma('vm:prefer-inline')
  $Res call({Object? type = null, Object? data = null}) {
    return _then(
      UnknownEvent(
        null == type
            ? _self.type
            : type // ignore: cast_nullable_to_non_nullable
                  as String,
        null == data
            ? _self._data
            : data // ignore: cast_nullable_to_non_nullable
                  as Map<String, Object?>,
      ),
    );
  }
}
