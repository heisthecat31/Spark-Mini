import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../Model/APIFrame.dart';
import 'tape_ffi.dart';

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

  // Tape FFI stuff
  int _tapeHandle = 0;
  bool _useTape = false;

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
        (!onlyRecordPrivate || (frame.private_match ?? false) == true);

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
      _startNewSession(frame.sessionid, prefs);
    } else if (frame.sessionid != currentSessionId && frame.sessionid.isNotEmpty) {
      _stopAndSave(prefs);
      _startNewSession(frame.sessionid, prefs);
    }

    lastValidMatchTime = DateTime.now();

    final now = DateTime.now();
    if (lastRecordedTime != null &&
        now.difference(lastRecordedTime).inMilliseconds < targetDeltaMs * 0.85) {
      return;
    }
    lastRecordedTime = now;

    final jsonStr = jsonEncode(frame.raw ?? {});
    
    // Tape FFI Streaming
    if (_useTape && _tapeHandle != 0) {
      TapeFFI.instance.writeFrame(_tapeHandle, now.millisecondsSinceEpoch, jsonStr);
    }

    // Legacy echoreplay buffering
    final saveEchoreplay = prefs.getBool('saveEchoreplay') ?? true;
    if (saveEchoreplay) {
      final timestampStr = DateFormat('yyyy/MM/dd HH:mm:ss.SSS').format(now);
      echoreplayBuffer.add('$timestampStr\t$jsonStr');
    }
  }

  void _startNewSession(String sessionId, SharedPreferences prefs) async {
    currentSessionId = sessionId;
    sessionStartTime = DateTime.now();
    lastRecordedTime = DateTime.now();
    echoreplayBuffer.clear();
    
    _useTape = (prefs.getBool('saveTape') ?? true) && TapeFFI.instance.isReady;
    if (_useTape) {
      final dir = await getReplaysDirectory();
      final baseFileName = 'rec_${DateFormat('yyyy-MM-dd_HH-mm-ss').format(sessionStartTime)}';
      final tapePath = '${dir.path}/$baseFileName.tape';
      _tapeHandle = TapeFFI.instance.createTape(tapePath, sessionStartTime.millisecondsSinceEpoch);
    }

    isRecording = true;
  }

  Future<void> _stopAndSave(SharedPreferences prefs) async {
    if (!isRecording) {
      return;
    }

    isRecording = false;
    final lines = List<String>.from(echoreplayBuffer);
    final startTime = sessionStartTime ?? DateTime.now();

    echoreplayBuffer.clear();
    currentSessionId = '';
    
    if (_useTape && _tapeHandle != 0) {
      TapeFFI.instance.closeTape(_tapeHandle);
      _tapeHandle = 0;
    }

    if (lines.isNotEmpty) {
      await _writeReplayFiles(lines, startTime, prefs);
    }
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
          // Offload CPU-heavy zip compression to an isolate via compute()
          // to prevent freezing the Flutter UI thread at the end of a match.
          final zipBytes = await compute(_compressReplayContent, {
            'content': content,
            'filename': '$baseFileName.echoreplay',
          });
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

List<int> _compressReplayContent(Map<String, String> args) {
  final archive = Archive();
  final fileBytes = utf8.encode(args['content'] ?? '');
  archive.addFile(
      ArchiveFile(args['filename'] ?? 'replay.echoreplay', fileBytes.length, fileBytes));
  return ZipEncoder().encode(archive);
}
