import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Key-value persistence for offline mobile state (last Snapshot, SeenSummaries, SummaryLog, CatchUp).
/// Uses [FlutterSecureStorage] on device and web, and [MemoryLocalCacheStore] in tests.
abstract interface class LocalCacheStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Persists offline cache entries via [FlutterSecureStorage] (native Keychain/Keystore and Web local storage).
/// Fails open (returning null / ignoring errors) when the platform channel is unavailable.
final class SecureLocalCacheStore implements LocalCacheStore {
  const SecureLocalCacheStore();

  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } on Object {
      // Best-effort offline cache.
    }
  }

  @override
  Future<void> delete(String key) async {
    try {
      await _storage.delete(key: key);
    } on Object {
      // Best-effort offline cache.
    }
  }
}

/// In-memory cache store for unit and widget tests.
final class MemoryLocalCacheStore implements LocalCacheStore {
  MemoryLocalCacheStore([Map<String, String>? initial]) : data = {...?initial};

  final Map<String, String> data;

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

final localCacheStoreProvider = Provider<LocalCacheStore>((ref) => const SecureLocalCacheStore());

String snapshotCacheKey(String boxId) => 'swarmbox.cache.$boxId.snapshot.v1';
String seenSummariesCacheKey(String boxId) => 'swarmbox.cache.$boxId.seen_summaries.v1';
String summaryLogCacheKey(String boxId) => 'swarmbox.cache.$boxId.summary_log.v1';
String catchUpCacheKey(String boxId) => 'swarmbox.cache.$boxId.catch_up.v1';

/// The app's language chosen in Settings › Language (`system`, `en`, `pt`), kept on this device.
const localeChoiceKey = 'swarmbox.settings.locale.v1';

/// Settings › Feedback's haptics switch (`on`, `off`), kept on this device.
const hapticsChoiceKey = 'swarmbox.settings.haptics.v1';

/// Settings › Notifications' per-kind switches (JSON object), kept on this device.
const notificationsPrefsKey = 'swarmbox.settings.notifications.v1';

/// Recent search entry ids (JSON list of strings), kept on this device.
const searchRecentsKey = 'swarmbox.search.recents.v1';

/// Onboarding: whether the welcome was seen (`seen`), kept on this device.
const onboardingWelcomeKey = 'swarmbox.onboarding.welcome.v1';

/// Onboarding: the tips in context already dismissed or acted on (their names, comma-separated), kept on this device.
const onboardingTipsKey = 'swarmbox.onboarding.tips.v1';
