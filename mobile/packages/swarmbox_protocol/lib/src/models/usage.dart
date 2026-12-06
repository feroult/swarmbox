import 'package:freezed_annotation/freezed_annotation.dart';

import '../wire/converters.dart';
import '../wire/seq.dart';
import 'enums.dart';

part 'usage.freezed.dart';
part 'usage.g.dart';

/// `GET /m/v1/usage?period=` (usage-report.schema.json, 1.9): what the agents spent, in US dollars at list prices.
@freezed
abstract class UsageReport with _$UsageReport {
  const factory UsageReport({
    @TimestampConverter() required DateTime serverTime,
    @SeqConverter() required Seq seq,
    @JsonKey(unknownEnumValue: UsagePeriod.unknown) required UsagePeriod period,

    /// Where the period starts; null for all.
    @NullableTimestampConverter() DateTime? since,

    /// The oldest record of the ledger; null when it is empty.
    @NullableTimestampConverter() DateTime? firstRecord,

    /// The date of the list prices (`2026-11-15`).
    required String pricesAsOf,
    required UsageTotal total,

    /// The span of the same length just before; null for all.
    UsagePrevious? previous,
    @JsonKey(unknownEnumValue: UsageBucket.unknown) required UsageBucket bucket,

    /// Per bucket, oldest first; a bucket with no usage is left out.
    @Default(<UsagePoint>[]) List<UsagePoint> series,
    @Default(<UsageAgentRow>[]) List<UsageAgentRow> agents,
    @Default(<UsageModelRow>[]) List<UsageModelRow> models,
    @Default(<UsageWorktreeRow>[]) List<UsageWorktreeRow> worktrees,

    /// A list or the series was cut; [total] still counts everything.
    required bool truncated,
  }) = _UsageReport;

  factory UsageReport.fromJson(Map<String, Object?> json) => _$UsageReportFromJson(json);
}

/// Tokens per kind; [cacheWrite] counts the 5-minute and the 1-hour writes.
@freezed
abstract class UsageTokens with _$UsageTokens {
  const factory UsageTokens({
    required int input,
    required int output,
    required int cacheRead,
    required int cacheWrite,
  }) = _UsageTokens;

  factory UsageTokens.fromJson(Map<String, Object?> json) => _$UsageTokensFromJson(json);
}

/// The cost per kind of token, and of web searches: the breakdown.
@freezed
abstract class UsageCostKinds with _$UsageCostKinds {
  const factory UsageCostKinds({
    required double input,
    required double output,
    required double cacheRead,
    required double cacheWrite,
    required double webSearch,
  }) = _UsageCostKinds;

  factory UsageCostKinds.fromJson(Map<String, Object?> json) => _$UsageCostKindsFromJson(json);
}

/// A period's totals.
@freezed
abstract class UsageTotal with _$UsageTotal {
  const factory UsageTotal({
    required double cost,
    required int totalTokens,
    required UsageTokens tokens,

    /// Tokens of models with no price: in no cost.
    required int unpricedTokens,
    required UsageCostKinds costKinds,

    /// Cache reads over the prompt, 0 to 1; null with no prompt.
    double? cacheHit,

    /// What the cache saved against the input price.
    required double cacheSaved,
    required int sessions,
    required int messages,
  }) = _UsageTotal;

  factory UsageTotal.fromJson(Map<String, Object?> json) => _$UsageTotalFromJson(json);
}

/// The span before the period, to compare with.
@freezed
abstract class UsagePrevious with _$UsagePrevious {
  const factory UsagePrevious({
    @TimestampConverter() required DateTime start,
    @TimestampConverter() required DateTime end,
    required double cost,
    required int totalTokens,
    required UsageTokens tokens,
    required int unpricedTokens,
    double? cacheHit,
    required int sessions,
  }) = _UsagePrevious;

  factory UsagePrevious.fromJson(Map<String, Object?> json) => _$UsagePreviousFromJson(json);
}

/// One bucket of the series, split by agent.
@freezed
abstract class UsagePoint with _$UsagePoint {
  const factory UsagePoint({
    @TimestampConverter() required DateTime start,
    required double cost,
    required int totalTokens,
    @Default(<UsageAgentShare>[]) List<UsageAgentShare> agents,
  }) = _UsagePoint;

  factory UsagePoint.fromJson(Map<String, Object?> json) => _$UsagePointFromJson(json);
}

/// One agent's part of a [UsagePoint].
@freezed
abstract class UsageAgentShare with _$UsageAgentShare {
  const factory UsageAgentShare({required String agent, required double cost, required int totalTokens}) =
      _UsageAgentShare;

  factory UsageAgentShare.fromJson(Map<String, Object?> json) => _$UsageAgentShareFromJson(json);
}

/// A row per agent.
@freezed
abstract class UsageAgentRow with _$UsageAgentRow {
  const factory UsageAgentRow({
    /// The box's agent id (`claude`).
    required String agent,

    /// Its name as the Studio shows it (`Claude Code`).
    required String label,
    required double cost,
    required int totalTokens,
    required UsageTokens tokens,
    double? cacheHit,
    required int sessions,
    required int messages,
    @NullableTimestampConverter() DateTime? last,
  }) = _UsageAgentRow;

  factory UsageAgentRow.fromJson(Map<String, Object?> json) => _$UsageAgentRowFromJson(json);
}

/// A row per model.
@freezed
abstract class UsageModelRow with _$UsageModelRow {
  const factory UsageModelRow({
    required String model,
    required double cost,
    required int totalTokens,
    required UsageTokens tokens,
    double? cacheHit,
    required int messages,

    /// Its list price; null when the box has none.
    UsagePrice? price,
  }) = _UsageModelRow;

  factory UsageModelRow.fromJson(Map<String, Object?> json) => _$UsageModelRowFromJson(json);
}

/// A model's list price, dollars per million tokens.
@freezed
abstract class UsagePrice with _$UsagePrice {
  const factory UsagePrice({required double input, required double output, required double cacheRead}) = _UsagePrice;

  factory UsagePrice.fromJson(Map<String, Object?> json) => _$UsagePriceFromJson(json);
}

/// A row per folder and agent (the Studio's "by worktree").
@freezed
abstract class UsageWorktreeRow with _$UsageWorktreeRow {
  const factory UsageWorktreeRow({
    /// Its short name (`shop-api · retry-jitter`).
    required String worktree,

    /// With the home as `~`.
    required String path,
    String? branch,
    required String agent,
    required double cost,
    required int totalTokens,
    required int sessions,
    @NullableTimestampConverter() DateTime? last,
  }) = _UsageWorktreeRow;

  factory UsageWorktreeRow.fromJson(Map<String, Object?> json) => _$UsageWorktreeRowFromJson(json);
}
