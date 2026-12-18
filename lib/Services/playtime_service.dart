import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../Model/APIFrame.dart';
import '../main.dart';

/// Backend that owns the shared playtime pool. Same host the TTS endpoint uses.
const String _sparkApiUrl = 'https://sparkapi-production-e6df.up.railway.app';

/// Preference keys. `totalPlaytimeSeconds` deliberately matches the name the PC
/// client uses for the same quantity, so the two stay easy to reason about together.
const String kPrefTotalPlaytime = 'totalPlaytimeSeconds';
const String kPrefShareGlobalPlaytime = 'shareGlobalPlaytime';
const String kPrefPlaytimeDeviceId = 'playtimeDeviceId';

/// How often playtime is banked. One second is fine — this is a clock, not a poll.
const Duration _tickInterval = Duration(seconds: 1);

/// Report and persist cadence, matching the PC client's 60s heartbeat.
const Duration _reportInterval = Duration(seconds: 60);

/// The community figure moves in hours per minute across every install, so there
/// is nothing to gain from asking for it often.
const Duration _globalRefreshInterval = Duration(minutes: 5);

/// A frame older than this means Echo has stopped answering, so the clock stops.
const Duration _connectionTimeout = Duration(seconds: 5);

/// Discards a tick that spans a suspend/resume gap rather than crediting it.
const double _maxTickSeconds = 30;

class PlaytimeState {
  const PlaytimeState({
    this.sessionSeconds = 0,
    this.allTimeSeconds = 0,
    this.globalSeconds,
  });

  /// Seconds banked since this launch.
  final double sessionSeconds;

  /// Lifetime seconds for this install, including this session.
  final double allTimeSeconds;

  /// Community-wide total, or null when it has not been fetched yet.
  final double globalSeconds;

  PlaytimeState copyWith({
    double sessionSeconds,
    double allTimeSeconds,
    double globalSeconds,
    bool clearGlobal = false,
  }) {
    return PlaytimeState(
      sessionSeconds: sessionSeconds ?? this.sessionSeconds,
      allTimeSeconds: allTimeSeconds ?? this.allTimeSeconds,
      globalSeconds: clearGlobal ? null : (globalSeconds ?? this.globalSeconds),
    );
  }
}

final playtimeServiceProvider =
    StateNotifierProvider<PlaytimeService, PlaytimeState>((ref) {
  return PlaytimeService(ref);
});

/// Tracks how long this install has had Echo connected, contributes that to the
/// shared pool, and exposes the community total for display.
///
/// Reports the running lifetime total rather than a delta since the last report.
/// That makes the call idempotent: it rides a fire-and-forget timer whose response
/// nobody inspects, so a dropped reply, a retry or a duplicate has to cost nothing,
/// and a device that was offline for a week simply catches up on its next report.
class PlaytimeService extends StateNotifier<PlaytimeState> {
  PlaytimeService(this._ref) : super(const PlaytimeState()) {
    _init();
  }

  final Ref _ref;

  Timer _tick;
  Timer _report;
  Timer _globalRefresh;

  DateTime _lastTickAt = DateTime.now();
  DateTime _lastFrameAt;
  double _baseSeconds = 0;
  String _deviceId;
  String _version = '';
  bool _disposed = false;

  Future<void> _init() async {
    final prefs = _ref.read(sharedPreferencesProvider);

    // Snapshotted once, before this session is added on top, so the all-time
    // figure survives restarts the same way it does on the PC client.
    _baseSeconds = prefs.getDouble(kPrefTotalPlaytime) ?? 0;
    state = state.copyWith(allTimeSeconds: _baseSeconds);

    _deviceId = await _resolveDeviceId(prefs);

    try {
      final info = await PackageInfo.fromPlatform();
      _version = info.version;
    } catch (_) {
      // Version is decoration on the server side; not worth failing over.
    }

    if (_disposed) return;

    // Every successful fetch replaces the frame object, so a notification here
    // means Echo answered just now. Nothing else in the app tracks that.
    _ref.listen<APIFrame>(frameProvider, (previous, next) {
      _lastFrameAt = DateTime.now();
    });

    _tick = Timer.periodic(_tickInterval, (_) => _bank());
    _report = Timer.periodic(_reportInterval, (_) => _persistAndReport());
    _globalRefresh =
        Timer.periodic(_globalRefreshInterval, (_) => refreshGlobal());

    await refreshGlobal();
  }

  /// A stable, opaque id for this install.
  ///
  /// Android has not exposed a real hardware address since 6.0, so unlike the PC
  /// client — which hashes the MAC — there is nothing to derive this from. A random
  /// id generated once and persisted serves the same purpose: the server only needs
  /// to tell installs apart to de-duplicate and rate-limit them, never to identify
  /// them. Reinstalling produces a new id and therefore a new row.
  Future<String> _resolveDeviceId(SharedPreferences prefs) async {
    final existing = prefs.getString(kPrefPlaytimeDeviceId);
    if (existing != null && existing.length >= 8) return existing;

    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final id = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    await prefs.setString(kPrefPlaytimeDeviceId, id);
    return id;
  }

  bool get _echoConnected {
    if (_lastFrameAt == null) return false;
    return DateTime.now().difference(_lastFrameAt) < _connectionTimeout;
  }

  void _bank() {
    final now = DateTime.now();
    final delta = now.difference(_lastTickAt).inMilliseconds / 1000.0;
    _lastTickAt = now;

    if (!_echoConnected || delta <= 0 || delta >= _maxTickSeconds) return;

    final session = state.sessionSeconds + delta;
    state = state.copyWith(
      sessionSeconds: session,
      allTimeSeconds: _baseSeconds + session,
    );
  }

  Future<void> _persistAndReport() async {
    final prefs = _ref.read(sharedPreferencesProvider);
    await prefs.setDouble(kPrefTotalPlaytime, state.allTimeSeconds);
    await _sendReport(prefs);
  }

  Future<void> _sendReport(SharedPreferences prefs) async {
    if (!(prefs.getBool(kPrefShareGlobalPlaytime) ?? true)) return;
    if (_deviceId == null) return;
    if (state.allTimeSeconds <= 0) return;

    // The EchoVR name off the live frame. Spark Mini has no Discord login, so this
    // is the same source the PC client falls back to when Discord is unavailable.
    final frame = _ref.read(frameProvider);
    final name = frame?.client_name;

    try {
      await http
          .post(
            Uri.parse('$_sparkApiUrl/playtime'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'device_id': _deviceId,
              'seconds': state.allTimeSeconds,
              'version': _version,
              if (name != null && name.trim().isNotEmpty) 'display_name': name,
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // Best effort. A missed report costs nothing: the next one carries the
      // same running total.
    }
  }

  Future<void> refreshGlobal() async {
    try {
      final response = await http
          .get(Uri.parse('$_sparkApiUrl/playtime/total'))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return;

      final body = jsonDecode(response.body);
      final total = body['total_seconds'];
      if (total is num && !_disposed) {
        state = state.copyWith(globalSeconds: total.toDouble());
      }
    } catch (_) {
      // Leave the last known value in place rather than blanking the label.
    }
  }

  /// Flushes the current total to disk. Called when the app is backgrounded so a
  /// process death loses seconds rather than the whole session.
  Future<void> flush() async {
    final prefs = _ref.read(sharedPreferencesProvider);
    await prefs.setDouble(kPrefTotalPlaytime, state.allTimeSeconds);
  }

  @override
  void dispose() {
    _disposed = true;
    _tick?.cancel();
    _report?.cancel();
    _globalRefresh?.cancel();
    super.dispose();
  }
}

/// "1h 23m" / "45m" — one person's playtime.
String formatPlaytime(double totalSeconds) {
  final d = Duration(seconds: totalSeconds.round());
  if (d.inHours >= 1) return '${d.inHours}h ${d.inMinutes % 60}m';
  return '${d.inMinutes}m';
}

/// "3d 4h" / "12h 30m" — this install's lifetime, which reaches days.
String formatAllTimePlaytime(double totalSeconds) {
  final d = Duration(seconds: totalSeconds.round());
  if (d.inDays >= 1) return '${d.inDays}d ${d.inHours % 24}h';
  if (d.inHours >= 1) return '${d.inHours}h ${d.inMinutes % 60}m';
  return '${d.inMinutes}m';
}

/// "9,999 h" / "10.0k h" / "1.0M h" — every install summed, so it reaches millions
/// and has to stay narrow enough for a stat row. Thresholds account for the
/// rounding that follows, so 999,999 h reads "1.0M h" and not "1,000.0k h".
String formatGlobalPlaytime(double totalSeconds) {
  final hours = totalSeconds / 3600;
  if (hours >= 999950) return '${(hours / 1000000).toStringAsFixed(1)}M h';
  if (hours >= 9999.5) return '${(hours / 1000).toStringAsFixed(1)}k h';
  return '${hours.round()} h';
}
