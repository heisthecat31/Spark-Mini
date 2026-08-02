import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../Model/APIFrame.dart';

final replayServiceProvider = Provider<ReplayService>((ref) {
  return ReplayService.instance;
});

final replayPathProvider = FutureProvider<String>((ref) async {
  return await ReplayService.getReplaysFolderPath();
});

class ReplayService {
  static final ReplayService instance = ReplayService._internal();
  ReplayService._internal();

  bool isRecording = false;
  String currentSessionId = '';
  DateTime sessionStartTime;
  DateTime lastRecordedTime;
  List<String> echoreplayBuffer = [];

  DateTime lastValidMatchTime;

  // Target delta time ~33.3ms (30 fps) to prevent excessive storage usage
  static const double targetDeltaMs = 33.3;

  static Future<Directory> getReplaysDirectory() async {
    Directory dir;
    if (Platform.isAndroid) {
      dir = Directory('/sdcard/Spark-mini/replays');
    } else {
      final docDir = await getApplicationDocumentsDirectory();
      dir = Directory('${docDir.path}/Spark-mini/replays');
    }
    if (!await dir.exists()) {
      try {
        await dir.create(recursive: true);
      } catch (e) {
        final fallback = await getApplicationDocumentsDirectory();
        dir = Directory('${fallback.path}/Spark-mini/replays');
        if (!await dir.exists()) {
          await dir.create(recursive: true);
        }
      }
    }
    return dir;
  }

  static Future<String> getReplaysFolderPath() async {
    final dir = await getReplaysDirectory();
    return dir.path;
  }

  void onNewFrame(APIFrame frame, SharedPreferences prefs) {
    final saveReplays = prefs.getBool('saveReplays') ?? false;
    if (!saveReplays) {
      if (isRecording) {
        _stopAndSave(prefs);
      }
      return;
    }

    final onlyRecordPrivate = prefs.getBool('onlyRecordPrivateReplays') ?? false;
    final inMatch = frame != null &&
        frame.sessionid != null &&
        frame.sessionid.isNotEmpty &&
        frame.game_status != null &&
        frame.game_status.isNotEmpty &&
        frame.game_status != 'lobby' &&
        (!onlyRecordPrivate || frame.match_type == 'echo_arena_private');

    if (!inMatch) {
      if (isRecording) {
        final now = DateTime.now();
        if (lastValidMatchTime == null ||
            now.difference(lastValidMatchTime).inSeconds >= 5) {
          _stopAndSave(prefs);
        }
      }
      return;
    }

    if (!isRecording) {
      _startNewSession(frame.sessionid);
    } else if (frame.sessionid != currentSessionId && frame.sessionid.isNotEmpty) {
      _stopAndSave(prefs);
      _startNewSession(frame.sessionid);
    }

    lastValidMatchTime = DateTime.now();

    final now = DateTime.now();
    if (lastRecordedTime != null &&
        now.difference(lastRecordedTime).inMilliseconds < targetDeltaMs * 0.85) {
      return;
    }
    lastRecordedTime = now;

    final timestampStr = DateFormat('yyyy/MM/dd HH:mm:ss.SSS').format(now);
    final jsonStr = jsonEncode(frame.raw ?? {});
    echoreplayBuffer.add('$timestampStr\t$jsonStr');
  }

  void _startNewSession(String sessionId) {
    currentSessionId = sessionId;
    sessionStartTime = DateTime.now();
    lastRecordedTime = DateTime.now();
    echoreplayBuffer.clear();
    isRecording = true;
  }

  Future<void> _stopAndSave(SharedPreferences prefs) async {
    if (!isRecording || echoreplayBuffer.isEmpty) {
      isRecording = false;
      return;
    }

    isRecording = false;
    final lines = List<String>.from(echoreplayBuffer);
    final startTime = sessionStartTime ?? DateTime.now();

    echoreplayBuffer.clear();
    currentSessionId = '';

    await _writeReplayFiles(lines, startTime, prefs);
  }

  Future<void> _writeReplayFiles(
      List<String> lines,
      DateTime startTime,
      SharedPreferences prefs) async {
    try {
      final dir = await getReplaysDirectory();
      final baseFileName =
          'rec_${DateFormat('yyyy-MM-dd_HH-mm-ss').format(startTime)}';

      final saveEchoreplay = prefs.getBool('saveEchoreplay') ?? true; // Default true
      final useCompression = prefs.getBool('useCompression') ?? true; // Default true (heavy compression ~90% savings)

      if (saveEchoreplay) {
        final echoreplayPath = '${dir.path}/$baseFileName.echoreplay';
        final content = lines.join('\n');
        if (useCompression) {
          // Zip compress .echoreplay matching PC Spark's useCompression (~90% storage reduction)
          final archive = Archive();
          final fileBytes = utf8.encode(content);
          archive.addFile(
              ArchiveFile('$baseFileName.echoreplay', fileBytes.length, fileBytes));
          final zipBytes = ZipEncoder().encode(archive);
          if (zipBytes != null) {
            await File(echoreplayPath).writeAsBytes(zipBytes);
          }
        } else {
          await File(echoreplayPath).writeAsString(content);
        }
      }
    } catch (e) {
      print('Error saving replay file: $e');
    }
  }
}
