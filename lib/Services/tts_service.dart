import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../Model/APIFrame.dart';
import '../main.dart';

final ttsServiceProvider = Provider<TTSService>((ref) {
  final service = TTSService(ref);
  ref.onDispose(() => service.dispose());
  return service;
});

class TTSService {
  final Ref ref;
  final AudioPlayer audioPlayer = AudioPlayer();
  APIFrame _previousFrame;
  String _lastAnnouncedIP;

  TTSService(this.ref) {
    ref.listen<APIFrame>(frameProvider, (previous, next) {
      if (previous != null) {
        _previousFrame = previous;
      }
      _handleFrame(next);
    });
  }

  void dispose() {
    audioPlayer.dispose();
  }

  void speak(String text, {bool force = false}) async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (!force && !(prefs.getBool('enableTTS') ?? false)) return;

    final bool isFemale = prefs.getBool('ttsFemaleVoice') ?? false;
    final String voiceName = isFemale ? "en-US-Wavenet-C" : "en-US-Wavenet-D";
    final double speed = prefs.getDouble('ttsSpeed') ?? 1.0;
    final double volume = prefs.getDouble('ttsVolume') ?? 1.0;

    try {
      final dir = await getTemporaryDirectory();
      final cacheDir = Directory('${dir.path}/tts_cache');
      if (!await cacheDir.exists()) {
        await cacheDir.create(recursive: true);
      }

      final String safeKey =
          base64UrlEncode(utf8.encode('$text|$voiceName|$speed'))
              .replaceAll('=', '');
      final file = File('${cacheDir.path}/$safeKey.mp3');

      if (await file.exists() && await file.length() > 0) {
        await audioPlayer.setVolume(volume);
        await audioPlayer.play(DeviceFileSource(file.path));
        return;
      }

      final response = await http.post(
        Uri.parse('https://sparkapi-production-e6df.up.railway.app/tts'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          "text": text,
          "language_code": voiceName,
          "voice_name": voiceName,
          "speaking_rate": speed
        }),
      );

      if (response.statusCode == 200) {
        final bytes = response.bodyBytes;
        await file.writeAsBytes(bytes);
        await audioPlayer.setVolume(volume);
        await audioPlayer.play(DeviceFileSource(file.path));
      }
    } catch (e) {
      print("TTS Error: $e");
    }
  }

  void _handleFrame(APIFrame currentFrame) {
    if (currentFrame == null) return;
    
    // If no previous frame to compare, just save current and return
    if (_previousFrame == null || _previousFrame.sessionid != currentFrame.sessionid) {
      _previousFrame = currentFrame;
      return;
    }

    final prefs = ref.read(sharedPreferencesProvider);
    if (!(prefs.getBool('enableTTS') ?? false)) {
      _previousFrame = currentFrame;
      return;
    }

    // Check Player Joins/Leaves/Switches
    if ((prefs.getBool('ttsPlayerJoin') ?? prefs.getBool('ttsPlayerJoinLeave') ?? false) ||
        (prefs.getBool('ttsPlayerLeave') ?? prefs.getBool('ttsPlayerJoinLeave') ?? false) ||
        (prefs.getBool('ttsPlayerSwitch') ?? false)) {
      _checkPlayerChanges(_previousFrame, currentFrame, prefs);
    }

    // Check Pauses
    if (prefs.getBool('ttsPauses') ?? false) {
      _checkPauses(_previousFrame, currentFrame);
    }

    // Check Goals
    if ((prefs.getBool('ttsGoals') ?? false) ||
        (prefs.getBool('ttsGoalSpeed') ?? false) ||
        (prefs.getBool('ttsGoalDistance') ?? false)) {
      _checkGoals(_previousFrame, currentFrame, prefs);
    }

    // Check Throw Speed
    if (prefs.getBool('ttsThrowSpeed') ?? false) {
      _checkThrowSpeed(_previousFrame, currentFrame, prefs);
    }

    // Check Boost Speed
    if (prefs.getBool('ttsMaxBoostSpeed') ?? false) {
      _checkBoostSpeed(_previousFrame, currentFrame, prefs);
    }

    // Check Joust & Tube Exit Speed
    if ((prefs.getBool('ttsJoustTime') ?? false) ||
        (prefs.getBool('ttsJoustSpeed') ?? false) ||
        (prefs.getBool('ttsTubeExitSpeed') ?? false)) {
      _checkJoustsAndTubeExit(_previousFrame, currentFrame, prefs);
    }

    // Check Rules Changed
    if (prefs.getBool('ttsRulesChanged') ?? false) {
      _checkRulesChanged(_previousFrame, currentFrame);
    }

    // Check Ping Spikes
    if (prefs.getBool('ttsPingSpike') ?? false) {
      _checkPingSpikes(currentFrame, prefs);
    }

    // Check Server Location
    if ((prefs.getBool('ttsServerLocation') ?? false) &&
        currentFrame.sessionip != null &&
        currentFrame.sessionip.isNotEmpty &&
        currentFrame.sessionip != "127.0.0.1" &&
        currentFrame.sessionip != _lastAnnouncedIP) {
      _lastAnnouncedIP = currentFrame.sessionip;
      _checkServerLocation(currentFrame.sessionip);
    }

    _previousFrame = currentFrame;
  }

  void _checkServerLocation(String ip) async {
    try {
      final response = await http.get(Uri.parse('http://ip-api.com/json/$ip'));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data != null && data['status'] == 'success') {
          String loc = "${data['city']}, ${data['regionName']}";
          if (data['org'] == "AWS EC2 (us-east-1)" || data['org'] == "Amazon.com, Inc.") {
            loc = "Ashburn, Virginia";
          }
          speak(loc);
        }
      }
    } catch (e) {
      print("IP Geo Error: $e");
    }
  }

  String _formatNumber(double val, SharedPreferences prefs, {int defaultDecimals = 1}) {
    bool specific = prefs.getBool('ttsSpecific') ?? false;
    return val.toStringAsFixed(specific ? 2 : defaultDecimals);
  }

  void _checkPlayerChanges(APIFrame prev, APIFrame curr, SharedPreferences prefs) {
    Set<String> allPrevPlayers = {};
    Set<String> allCurrPlayers = {};
    Map<String, String> prevTeams = {};
    Map<String, String> currTeams = {};

    for (int i = 0; i < prev.teams.length; i++) {
      for (var p in prev.teams[i].players) {
        allPrevPlayers.add(p.name);
        prevTeams[p.name] = prev.teams[i].team;
      }
    }
    for (int i = 0; i < curr.teams.length; i++) {
      for (var p in curr.teams[i].players) {
        allCurrPlayers.add(p.name);
        currTeams[p.name] = curr.teams[i].team;
      }
    }

    final joined = allCurrPlayers.difference(allPrevPlayers);
    final left = allPrevPlayers.difference(allCurrPlayers);
    final stayed = allPrevPlayers.intersection(allCurrPlayers);

    if (prefs.getBool('ttsPlayerJoin') ?? prefs.getBool('ttsPlayerJoinLeave') ?? false) {
      for (var player in joined) {
        speak("$player joined");
      }
    }
    if (prefs.getBool('ttsPlayerLeave') ?? prefs.getBool('ttsPlayerJoinLeave') ?? false) {
      for (var player in left) {
        speak("$player left");
      }
    }

    if (prefs.getBool('ttsPlayerSwitch') ?? false) {
      for (var player in stayed) {
        if (prevTeams[player] != currTeams[player] && currTeams[player] != null) {
          speak("$player switched to ${currTeams[player]}");
        }
      }
    }
  }

  void _checkPauses(APIFrame prev, APIFrame curr) {
    if (prev.game_status != "paused" && curr.game_status == "paused") {
      speak("Game paused");
    } else if (prev.game_status == "paused" && curr.game_status != "paused") {
      speak("Game unpaused");
    }
  }

  void _checkGoals(APIFrame prev, APIFrame curr, SharedPreferences prefs) async {
    if (prev.blue_points != curr.blue_points || prev.orange_points != curr.orange_points) {
      bool goalsEnabled = prefs.getBool('ttsGoals') ?? false;
      bool speedEnabled = prefs.getBool('ttsGoalSpeed') ?? false;
      bool distEnabled = prefs.getBool('ttsGoalDistance') ?? false;

      APIFrame latestFrame = curr;
      APILastScore score = latestFrame.last_score;

      // In Echo VR API /session, last_score disc_speed and distance_thrown can take ~150-400ms after points increment to populate.
      // Retry checking last_score up to 4 times (600ms total) if speed and distance are still 0.
      for (int i = 0; i < 4; i++) {
        score = latestFrame?.last_score;
        if (score != null && (score.disc_speed > 0 || score.distance_thrown > 0)) {
          break;
        }
        await Future.delayed(const Duration(milliseconds: 150));
        latestFrame = ref.read(frameProvider) ?? curr;
      }

      if (score != null &&
          (score.disc_speed > 0 || score.distance_thrown > 0) &&
          (speedEnabled || distEnabled)) {
        String distStr = _formatNumber(score.distance_thrown, prefs);
        String speedStr = _formatNumber(score.disc_speed, prefs);

        if (distEnabled && speedEnabled) {
          speak("$distStr meters. $speedStr meters per second");
        } else if (distEnabled) {
          speak("$distStr meters");
        } else if (speedEnabled) {
          speak("$speedStr meters per second");
        }
      } else if (goalsEnabled) {
        if (prev.blue_points != curr.blue_points) {
          speak("Blue team scored");
        }
        if (prev.orange_points != curr.orange_points) {
          speak("Orange team scored");
        }
      }
    }
  }

  void _checkThrowSpeed(APIFrame prev, APIFrame curr, SharedPreferences prefs) {
    if (curr.last_throw == null || prev.last_throw == null) return;
    if (curr.last_throw.total_speed != prev.last_throw.total_speed && curr.last_throw.total_speed > 10) {
      speak(_formatNumber(curr.last_throw.total_speed, prefs));
    }
  }

  void _checkBoostSpeed(APIFrame prev, APIFrame curr, SharedPreferences prefs) {
    if (curr.last_throw == null) return;
    double speed = curr.last_throw.total_speed;
    double prevSpeed = prev.last_throw?.total_speed ?? 0;
    if (speed > 25 && prevSpeed <= 25) {
      speak("${_formatNumber(speed, prefs)} meters per second");
    }
  }

  void _monitorJoust(APIFrame startFrame, int teamIndex, SharedPreferences prefs) async {
    double startGameClock = startFrame.game_clock;
    double maxTubeExitSpeed = 0;
    double maxSpeed = 0;
    Set<String> playersWhoExitedTube = {};

    int maxTimeoutMs = 10000;
    int intervalMs = 33;
    int elapsed = 0;
    String teamName = teamIndex == 0 ? "Blue" : "Orange";

    while (elapsed < maxTimeoutMs) {
      await Future.delayed(Duration(milliseconds: intervalMs));
      elapsed += intervalMs;
      
      APIFrame frame = ref.read(frameProvider);
      if (frame == null || frame.game_status != "playing") return;

      if (teamIndex >= frame.teams.length) return;
      APITeam team = frame.teams[teamIndex];
      for (APIPlayer player in team.players) {
        if (player.velocity == null || player.headPosition == null) continue;
        
        double speed = sqrt(player.velocity[0]*player.velocity[0] + player.velocity[1]*player.velocity[1] + player.velocity[2]*player.velocity[2]);
        
        double zPos = player.headPosition[2];
        
        bool exitedTube = teamIndex == 0 ? zPos > -40 : zPos < 40;
        
        if (exitedTube && !playersWhoExitedTube.contains(player.name)) {
          playersWhoExitedTube.add(player.name);
          if (speed > maxTubeExitSpeed) maxTubeExitSpeed = speed;
        }

        if (speed > maxSpeed) maxSpeed = speed;

        bool crossedMidline = teamIndex == 0 ? zPos > 0 : zPos < 0;
        if (crossedMidline) {
          double joustTime = startGameClock - frame.game_clock;
          
          if (prefs.getBool('ttsTubeExitSpeed') ?? false) {
            speak("${_formatNumber(maxTubeExitSpeed, prefs)} meters per second");
          }
          bool joustTimeEnabled = prefs.getBool('ttsJoustTime') ?? false;
          bool joustSpeedEnabled = prefs.getBool('ttsJoustSpeed') ?? false;
          
          if (joustTimeEnabled && joustSpeedEnabled) {
            speak("$teamName ${_formatNumber(joustTime, prefs)} ${_formatNumber(maxSpeed, prefs)} meters per second");
          } else if (joustTimeEnabled) {
            speak("$teamName ${_formatNumber(joustTime, prefs)}");
          } else if (joustSpeedEnabled) {
            speak("$teamName ${_formatNumber(maxSpeed, prefs)} meters per second");
          }
          return; 
        }
      }
    }
  }

  void _checkJoustsAndTubeExit(APIFrame prev, APIFrame curr, SharedPreferences prefs) {
    if (prev.game_status == "pre_match" && curr.game_status == "playing") {
      _monitorJoust(curr, 0, prefs);
      _monitorJoust(curr, 1, prefs);
    }
  }

  final Map<String, int> _lastPings = {};
  void _checkPingSpikes(APIFrame curr, SharedPreferences prefs) {
    for (var t in curr.teams) {
      for (var p in t.players) {
        int prevPing = _lastPings[p.name] ?? 0;
        if (p.ping >= 150 && prevPing < 150) {
          speak("${p.name}'s ping spiked to ${p.ping}");
        }
        _lastPings[p.name] = p.ping;
      }
    }
  }

  void _checkRulesChanged(APIFrame prev, APIFrame curr) {
    if (prev.rules_changed_at != curr.rules_changed_at && curr.rules_changed_by != null && curr.rules_changed_by.isNotEmpty) {
      speak("${curr.rules_changed_by} changed the rules");
    }
  }
}
