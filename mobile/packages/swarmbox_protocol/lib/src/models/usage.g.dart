// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'usage.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_UsageReport _$UsageReportFromJson(Map<String, dynamic> json) => $checkedCreate('_UsageReport', json, (
  $checkedConvert,
) {
  final val = _UsageReport(
    serverTime: $checkedConvert('server_time', (v) => const TimestampConverter().fromJson(v as String)),
    seq: $checkedConvert('seq', (v) => const SeqConverter().fromJson(v as String)),
    period: $checkedConvert('period', (v) => $enumDecode(_$UsagePeriodEnumMap, v, unknownValue: UsagePeriod.unknown)),
    since: $checkedConvert('since', (v) => const NullableTimestampConverter().fromJson(v as String?)),
    firstRecord: $checkedConvert('first_record', (v) => const NullableTimestampConverter().fromJson(v as String?)),
    pricesAsOf: $checkedConvert('prices_as_of', (v) => v as String),
    total: $checkedConvert('total', (v) => UsageTotal.fromJson(v as Map<String, dynamic>)),
    previous: $checkedConvert('previous', (v) => v == null ? null : UsagePrevious.fromJson(v as Map<String, dynamic>)),
    bucket: $checkedConvert('bucket', (v) => $enumDecode(_$UsageBucketEnumMap, v, unknownValue: UsageBucket.unknown)),
    series: $checkedConvert(
      'series',
      (v) =>
          (v as List<dynamic>?)?.map((e) => UsagePoint.fromJson(e as Map<String, dynamic>)).toList() ??
          const <UsagePoint>[],
    ),
    agents: $checkedConvert(
      'agents',
      (v) =>
          (v as List<dynamic>?)?.map((e) => UsageAgentRow.fromJson(e as Map<String, dynamic>)).toList() ??
          const <UsageAgentRow>[],
    ),
    models: $checkedConvert(
      'models',
      (v) =>
          (v as List<dynamic>?)?.map((e) => UsageModelRow.fromJson(e as Map<String, dynamic>)).toList() ??
          const <UsageModelRow>[],
    ),
    worktrees: $checkedConvert(
      'worktrees',
      (v) =>
          (v as List<dynamic>?)?.map((e) => UsageWorktreeRow.fromJson(e as Map<String, dynamic>)).toList() ??
          const <UsageWorktreeRow>[],
    ),
    truncated: $checkedConvert('truncated', (v) => v as bool),
  );
  return val;
}, fieldKeyMap: const {'serverTime': 'server_time', 'firstRecord': 'first_record', 'pricesAsOf': 'prices_as_of'});

Map<String, dynamic> _$UsageReportToJson(_UsageReport instance) => <String, dynamic>{
  'server_time': const TimestampConverter().toJson(instance.serverTime),
  'seq': const SeqConverter().toJson(instance.seq),
  'period': _$UsagePeriodEnumMap[instance.period]!,
  'since': const NullableTimestampConverter().toJson(instance.since),
  'first_record': const NullableTimestampConverter().toJson(instance.firstRecord),
  'prices_as_of': instance.pricesAsOf,
  'total': instance.total.toJson(),
  'previous': instance.previous?.toJson(),
  'bucket': _$UsageBucketEnumMap[instance.bucket]!,
  'series': instance.series.map((e) => e.toJson()).toList(),
  'agents': instance.agents.map((e) => e.toJson()).toList(),
  'models': instance.models.map((e) => e.toJson()).toList(),
  'worktrees': instance.worktrees.map((e) => e.toJson()).toList(),
  'truncated': instance.truncated,
};

const _$UsagePeriodEnumMap = {
  UsagePeriod.day: '24h',
  UsagePeriod.week: '7d',
  UsagePeriod.month: '30d',
  UsagePeriod.all: 'all',
  UsagePeriod.unknown: 'unknown',
};

const _$UsageBucketEnumMap = {
  UsageBucket.hour: 'hour',
  UsageBucket.day: 'day',
  UsageBucket.week: 'week',
  UsageBucket.unknown: 'unknown',
};

_UsageTokens _$UsageTokensFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_UsageTokens', json, ($checkedConvert) {
      final val = _UsageTokens(
        input: $checkedConvert('input', (v) => (v as num).toInt()),
        output: $checkedConvert('output', (v) => (v as num).toInt()),
        cacheRead: $checkedConvert('cache_read', (v) => (v as num).toInt()),
        cacheWrite: $checkedConvert('cache_write', (v) => (v as num).toInt()),
      );
      return val;
    }, fieldKeyMap: const {'cacheRead': 'cache_read', 'cacheWrite': 'cache_write'});

Map<String, dynamic> _$UsageTokensToJson(_UsageTokens instance) => <String, dynamic>{
  'input': instance.input,
  'output': instance.output,
  'cache_read': instance.cacheRead,
  'cache_write': instance.cacheWrite,
};

_UsageCostKinds _$UsageCostKindsFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_UsageCostKinds', json, ($checkedConvert) {
      final val = _UsageCostKinds(
        input: $checkedConvert('input', (v) => (v as num).toDouble()),
        output: $checkedConvert('output', (v) => (v as num).toDouble()),
        cacheRead: $checkedConvert('cache_read', (v) => (v as num).toDouble()),
        cacheWrite: $checkedConvert('cache_write', (v) => (v as num).toDouble()),
        webSearch: $checkedConvert('web_search', (v) => (v as num).toDouble()),
      );
      return val;
    }, fieldKeyMap: const {'cacheRead': 'cache_read', 'cacheWrite': 'cache_write', 'webSearch': 'web_search'});

Map<String, dynamic> _$UsageCostKindsToJson(_UsageCostKinds instance) => <String, dynamic>{
  'input': instance.input,
  'output': instance.output,
  'cache_read': instance.cacheRead,
  'cache_write': instance.cacheWrite,
  'web_search': instance.webSearch,
};

_UsageTotal _$UsageTotalFromJson(Map<String, dynamic> json) => $checkedCreate(
  '_UsageTotal',
  json,
  ($checkedConvert) {
    final val = _UsageTotal(
      cost: $checkedConvert('cost', (v) => (v as num).toDouble()),
      totalTokens: $checkedConvert('total_tokens', (v) => (v as num).toInt()),
      tokens: $checkedConvert('tokens', (v) => UsageTokens.fromJson(v as Map<String, dynamic>)),
      unpricedTokens: $checkedConvert('unpriced_tokens', (v) => (v as num).toInt()),
      costKinds: $checkedConvert('cost_kinds', (v) => UsageCostKinds.fromJson(v as Map<String, dynamic>)),
      cacheHit: $checkedConvert('cache_hit', (v) => (v as num?)?.toDouble()),
      cacheSaved: $checkedConvert('cache_saved', (v) => (v as num).toDouble()),
      sessions: $checkedConvert('sessions', (v) => (v as num).toInt()),
      messages: $checkedConvert('messages', (v) => (v as num).toInt()),
    );
    return val;
  },
  fieldKeyMap: const {
    'totalTokens': 'total_tokens',
    'unpricedTokens': 'unpriced_tokens',
    'costKinds': 'cost_kinds',
    'cacheHit': 'cache_hit',
    'cacheSaved': 'cache_saved',
  },
);

Map<String, dynamic> _$UsageTotalToJson(_UsageTotal instance) => <String, dynamic>{
  'cost': instance.cost,
  'total_tokens': instance.totalTokens,
  'tokens': instance.tokens.toJson(),
  'unpriced_tokens': instance.unpricedTokens,
  'cost_kinds': instance.costKinds.toJson(),
  'cache_hit': instance.cacheHit,
  'cache_saved': instance.cacheSaved,
  'sessions': instance.sessions,
  'messages': instance.messages,
};

_UsagePrevious _$UsagePreviousFromJson(Map<String, dynamic> json) => $checkedCreate('_UsagePrevious', json, (
  $checkedConvert,
) {
  final val = _UsagePrevious(
    start: $checkedConvert('start', (v) => const TimestampConverter().fromJson(v as String)),
    end: $checkedConvert('end', (v) => const TimestampConverter().fromJson(v as String)),
    cost: $checkedConvert('cost', (v) => (v as num).toDouble()),
    totalTokens: $checkedConvert('total_tokens', (v) => (v as num).toInt()),
    tokens: $checkedConvert('tokens', (v) => UsageTokens.fromJson(v as Map<String, dynamic>)),
    unpricedTokens: $checkedConvert('unpriced_tokens', (v) => (v as num).toInt()),
    cacheHit: $checkedConvert('cache_hit', (v) => (v as num?)?.toDouble()),
    sessions: $checkedConvert('sessions', (v) => (v as num).toInt()),
  );
  return val;
}, fieldKeyMap: const {'totalTokens': 'total_tokens', 'unpricedTokens': 'unpriced_tokens', 'cacheHit': 'cache_hit'});

Map<String, dynamic> _$UsagePreviousToJson(_UsagePrevious instance) => <String, dynamic>{
  'start': const TimestampConverter().toJson(instance.start),
  'end': const TimestampConverter().toJson(instance.end),
  'cost': instance.cost,
  'total_tokens': instance.totalTokens,
  'tokens': instance.tokens.toJson(),
  'unpriced_tokens': instance.unpricedTokens,
  'cache_hit': instance.cacheHit,
  'sessions': instance.sessions,
};

_UsagePoint _$UsagePointFromJson(Map<String, dynamic> json) => $checkedCreate('_UsagePoint', json, ($checkedConvert) {
  final val = _UsagePoint(
    start: $checkedConvert('start', (v) => const TimestampConverter().fromJson(v as String)),
    cost: $checkedConvert('cost', (v) => (v as num).toDouble()),
    totalTokens: $checkedConvert('total_tokens', (v) => (v as num).toInt()),
    agents: $checkedConvert(
      'agents',
      (v) =>
          (v as List<dynamic>?)?.map((e) => UsageAgentShare.fromJson(e as Map<String, dynamic>)).toList() ??
          const <UsageAgentShare>[],
    ),
  );
  return val;
}, fieldKeyMap: const {'totalTokens': 'total_tokens'});

Map<String, dynamic> _$UsagePointToJson(_UsagePoint instance) => <String, dynamic>{
  'start': const TimestampConverter().toJson(instance.start),
  'cost': instance.cost,
  'total_tokens': instance.totalTokens,
  'agents': instance.agents.map((e) => e.toJson()).toList(),
};

_UsageAgentShare _$UsageAgentShareFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_UsageAgentShare', json, ($checkedConvert) {
      final val = _UsageAgentShare(
        agent: $checkedConvert('agent', (v) => v as String),
        cost: $checkedConvert('cost', (v) => (v as num).toDouble()),
        totalTokens: $checkedConvert('total_tokens', (v) => (v as num).toInt()),
      );
      return val;
    }, fieldKeyMap: const {'totalTokens': 'total_tokens'});

Map<String, dynamic> _$UsageAgentShareToJson(_UsageAgentShare instance) => <String, dynamic>{
  'agent': instance.agent,
  'cost': instance.cost,
  'total_tokens': instance.totalTokens,
};

_UsageAgentRow _$UsageAgentRowFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_UsageAgentRow', json, ($checkedConvert) {
      final val = _UsageAgentRow(
        agent: $checkedConvert('agent', (v) => v as String),
        label: $checkedConvert('label', (v) => v as String),
        cost: $checkedConvert('cost', (v) => (v as num).toDouble()),
        totalTokens: $checkedConvert('total_tokens', (v) => (v as num).toInt()),
        tokens: $checkedConvert('tokens', (v) => UsageTokens.fromJson(v as Map<String, dynamic>)),
        cacheHit: $checkedConvert('cache_hit', (v) => (v as num?)?.toDouble()),
        sessions: $checkedConvert('sessions', (v) => (v as num).toInt()),
        messages: $checkedConvert('messages', (v) => (v as num).toInt()),
        last: $checkedConvert('last', (v) => const NullableTimestampConverter().fromJson(v as String?)),
      );
      return val;
    }, fieldKeyMap: const {'totalTokens': 'total_tokens', 'cacheHit': 'cache_hit'});

Map<String, dynamic> _$UsageAgentRowToJson(_UsageAgentRow instance) => <String, dynamic>{
  'agent': instance.agent,
  'label': instance.label,
  'cost': instance.cost,
  'total_tokens': instance.totalTokens,
  'tokens': instance.tokens.toJson(),
  'cache_hit': instance.cacheHit,
  'sessions': instance.sessions,
  'messages': instance.messages,
  'last': const NullableTimestampConverter().toJson(instance.last),
};

_UsageModelRow _$UsageModelRowFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_UsageModelRow', json, ($checkedConvert) {
      final val = _UsageModelRow(
        model: $checkedConvert('model', (v) => v as String),
        cost: $checkedConvert('cost', (v) => (v as num).toDouble()),
        totalTokens: $checkedConvert('total_tokens', (v) => (v as num).toInt()),
        tokens: $checkedConvert('tokens', (v) => UsageTokens.fromJson(v as Map<String, dynamic>)),
        cacheHit: $checkedConvert('cache_hit', (v) => (v as num?)?.toDouble()),
        messages: $checkedConvert('messages', (v) => (v as num).toInt()),
        price: $checkedConvert('price', (v) => v == null ? null : UsagePrice.fromJson(v as Map<String, dynamic>)),
      );
      return val;
    }, fieldKeyMap: const {'totalTokens': 'total_tokens', 'cacheHit': 'cache_hit'});

Map<String, dynamic> _$UsageModelRowToJson(_UsageModelRow instance) => <String, dynamic>{
  'model': instance.model,
  'cost': instance.cost,
  'total_tokens': instance.totalTokens,
  'tokens': instance.tokens.toJson(),
  'cache_hit': instance.cacheHit,
  'messages': instance.messages,
  'price': instance.price?.toJson(),
};

_UsagePrice _$UsagePriceFromJson(Map<String, dynamic> json) => $checkedCreate('_UsagePrice', json, ($checkedConvert) {
  final val = _UsagePrice(
    input: $checkedConvert('input', (v) => (v as num).toDouble()),
    output: $checkedConvert('output', (v) => (v as num).toDouble()),
    cacheRead: $checkedConvert('cache_read', (v) => (v as num).toDouble()),
  );
  return val;
}, fieldKeyMap: const {'cacheRead': 'cache_read'});

Map<String, dynamic> _$UsagePriceToJson(_UsagePrice instance) => <String, dynamic>{
  'input': instance.input,
  'output': instance.output,
  'cache_read': instance.cacheRead,
};

_UsageWorktreeRow _$UsageWorktreeRowFromJson(Map<String, dynamic> json) =>
    $checkedCreate('_UsageWorktreeRow', json, ($checkedConvert) {
      final val = _UsageWorktreeRow(
        worktree: $checkedConvert('worktree', (v) => v as String),
        path: $checkedConvert('path', (v) => v as String),
        branch: $checkedConvert('branch', (v) => v as String?),
        agent: $checkedConvert('agent', (v) => v as String),
        cost: $checkedConvert('cost', (v) => (v as num).toDouble()),
        totalTokens: $checkedConvert('total_tokens', (v) => (v as num).toInt()),
        sessions: $checkedConvert('sessions', (v) => (v as num).toInt()),
        last: $checkedConvert('last', (v) => const NullableTimestampConverter().fromJson(v as String?)),
      );
      return val;
    }, fieldKeyMap: const {'totalTokens': 'total_tokens'});

Map<String, dynamic> _$UsageWorktreeRowToJson(_UsageWorktreeRow instance) => <String, dynamic>{
  'worktree': instance.worktree,
  'path': instance.path,
  'branch': instance.branch,
  'agent': instance.agent,
  'cost': instance.cost,
  'total_tokens': instance.totalTokens,
  'sessions': instance.sessions,
  'last': const NullableTimestampConverter().toJson(instance.last),
};
