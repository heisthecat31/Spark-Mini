import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:spark_mini/Model/ColorSchemes.dart';
import '../Model/LinkTypes.dart';
import '../Services/tts_service.dart';
import '../Services/update_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';

class SettingsWidget extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(sharedPreferencesProvider);
    final echoVRIP = ref.watch(echoVRIPProvider);
    final echoVRPort = ref.watch(echoVRPortProvider);
    final versionNumber = ref.watch(versionNumberProvider);

    return ListView(padding: const EdgeInsets.all(12), children: <Widget>[
      Container(
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
        Card(
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 10,
                ),
                Text(
                  "Connection",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                Row(children: <Widget>[
                  Expanded(
                    child: ListTile(
                      leading: Icon(Icons.wifi_rounded),
                      title: Text("Quest IP Address"),
                      subtitle: Text(echoVRIP),
                    ),
                  ),
                  Container(
                    width: 125,
                    child: TextField(
                      maxLength: 15,
                      // controller:
                      //     new TextEditingController(text: echoVRIP),
                      keyboardType: TextInputType.numberWithOptions(
                          signed: true, decimal: true),
                      // decoration: inputDecoration,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (value) {
                        settings.setString('echoVRIP', value);
                        ref.refresh(sharedPreferencesProvider);
                      },
                    ),
                  ),
                  SizedBox(
                    width: 20,
                  ),
                ]),
                SizedBox(
                  height: 10,
                ),
                Row(children: <Widget>[
                  Expanded(
                    child: ListTile(
                      leading: Icon(Icons.wifi_rounded),
                      title: Text("Port (for PCVR)"),
                      subtitle: Text(echoVRPort),
                    ),
                  ),
                  Container(
                    width: 125,
                    child: TextField(
                      maxLength: 15,
                      // controller:
                      //     new TextEditingController(text: echoVRIP),
                      keyboardType: TextInputType.numberWithOptions(
                          signed: true, decimal: true),
                      // decoration: inputDecoration,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (value) {
                        settings.setString('echoVRPort', value);
                        ref.refresh(sharedPreferencesProvider);
                      },
                    ),
                  ),
                  SizedBox(
                    width: 20,
                  ),
                ]),
                SizedBox(
                  height: 10,
                ),
              ],
            )
          ]),
        ),
        Card(
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 10,
                ),
                Text(
                  "Links",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                Row(children: <Widget>[
                  Expanded(
                    child: ListTile(
                      title: Text("Link Type"),
                      subtitle: Text(
                          "Join as spectator or player. It is always recommended to use Choose links."),
                    ),
                  ),
                  DropdownButton<String>(
                      value: linkTypes[settings.getInt('linkType') ?? 0],
                      items: linkTypes.map((value) {
                        return DropdownMenuItem<String>(
                          value: value,
                          child: Text(value),
                        );
                      }).toList(),
                      onChanged: (value) {
                        settings.setInt('linkType', linkTypes.indexOf(value));
                        ref.refresh(sharedPreferencesProvider);
                      }),
                  SizedBox(
                    width: 20,
                  ),
                ]),

              ],
            )
          ]),
        ),
        Card(
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 10,
                ),
                Text(
                  "Spark Mini Settings",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                Row(children: <Widget>[
                  Expanded(
                    child: ListTile(
                      title: Text("Accent Color"),
                    ),
                  ),
                  DropdownButton<String>(
                      value: colorSchemes[settings.getInt('colorScheme') ?? 2]
                          ['name'],
                      items: colorSchemes.map((value) {
                        return DropdownMenuItem<String>(
                          value: value['name'],
                          child: Wrap(
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(left: 10),
                                child: Icon(
                                  Icons.color_lens,
                                  color: colorSchemes.singleWhere(
                                      (element) => element == value)['color'],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(left: 20),
                                child: Text(colorSchemes.singleWhere(
                                    (element) => element == value)['name']),
                              )
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (value) {
                        settings.setInt(
                            'colorScheme',
                            colorSchemes.indexWhere(
                                (element) => element['name'] == value));
                        ref.refresh(sharedPreferencesProvider);
                      }),
                  SizedBox(
                    width: 20,
                  ),
                ]),
                Row(
                  children: [
                    Expanded(
                      child: ListTile(
                        title: Text("Dark Mode"),
                      ),
                    ),
                    Switch(
                      value: settings.getBool('darkMode') ?? true,
                      onChanged: (bool value) {
                        settings.setBool('darkMode', value);
                        ref.refresh(sharedPreferencesProvider);
                      },
                    ),
                    SizedBox(
                      width: 20,
                    ),
                  ],
                ),
                SizedBox(
                  height: 10,
                ),
              ],
            )
          ]),
        ),
        Card(
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(height: 10),
                Text("Replay Recording",
                    style: TextStyle(fontWeight: FontWeight.bold)),
                Row(
                  children: [
                    Expanded(
                      child: ListTile(
                        title: Text("Enable Replay Recording (30 FPS)"),
                        subtitle: Text(
                            "Record replays at 30 FPS. When OFF, polls at 10 FPS to prevent Quest menu/button freezes."),
                      ),
                    ),
                    Switch(
                      value: settings.getBool('saveReplays') ?? false,
                      onChanged: (bool value) {
                        if (value && !(settings.getBool('saveReplays') ?? false)) {
                          showDialog(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: Row(
                                children: [
                                  Icon(Icons.warning_amber_rounded, color: Colors.amber),
                                  SizedBox(width: 10),
                                  Text("Performance & Storage Warning"),
                                ],
                              ),
                              content: Text(
                                "Enabling replay recording increases Echo VR polling to 30 FPS, which can increase Wi-Fi load and cause occasional menu lag on some Quest headsets.\n\n"
                                "When OFF, Spark Mini uses adaptive 10 FPS polling to keep Quest buttons and menus responsive.",
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(ctx).pop(),
                                  child: Text("OK"),
                                ),
                              ],
                            ),
                          );
                        }
                        settings.setBool('saveReplays', value);
                        ref.refresh(sharedPreferencesProvider);
                      },
                    ),
                    SizedBox(width: 20),
                  ],
                ),
                Opacity(
                  opacity: (settings.getBool('saveReplays') ?? false) ? 1.0 : 0.4,
                  child: Row(
                    children: [
                      Expanded(
                        child: ListTile(
                          title: Text("Only Record Private Matches"),
                          subtitle: Text(
                              "Only record when match_type is echo_arena_private"),
                          enabled: settings.getBool('saveReplays') ?? false,
                        ),
                      ),
                      Switch(
                        value: settings.getBool('onlyRecordPrivateReplays') ?? false,
                        onChanged: (settings.getBool('saveReplays') ?? false)
                            ? (bool value) {
                                settings.setBool('onlyRecordPrivateReplays', value);
                                ref.refresh(sharedPreferencesProvider);
                              }
                            : null,
                      ),
                      SizedBox(width: 20),
                    ],
                  ),
                ),

                Opacity(
                  opacity: (settings.getBool('saveReplays') ?? false) ? 1.0 : 0.4,
                  child: Row(
                    children: [
                      Expanded(
                        child: ListTile(
                          title: Text("Save .echoreplay Files"),
                          subtitle: Text("Standard text-based replay format"),
                          enabled: settings.getBool('saveReplays') ?? false,
                        ),
                      ),
                      Switch(
                        value: settings.getBool('saveEchoreplay') ?? true,
                        onChanged: (settings.getBool('saveReplays') ?? false)
                            ? (bool value) {
                                settings.setBool('saveEchoreplay', value);
                                ref.refresh(sharedPreferencesProvider);
                              }
                            : null,
                      ),
                      SizedBox(width: 20),
                    ],
                  ),
                ),
                Opacity(
                  opacity: (settings.getBool('saveReplays') ?? false) ? 1.0 : 0.4,
                  child: Row(
                    children: [
                      Expanded(
                        child: ListTile(
                          title: Text("Heavy Compression (.echoreplay)"),
                          subtitle: Text(
                              "Zip compress .echoreplay files (~90% storage savings)"),
                          enabled: settings.getBool('saveReplays') ?? false,
                        ),
                      ),
                      Switch(
                        value: settings.getBool('useCompression') ?? true,
                        onChanged: (settings.getBool('saveReplays') ?? false)
                            ? (bool value) {
                                settings.setBool('useCompression', value);
                                ref.refresh(sharedPreferencesProvider);
                              }
                            : null,
                      ),
                      SizedBox(width: 20),
                    ],
                  ),
                ),
                SizedBox(height: 10),
              ],
            )
          ]),
        ),
        Card(
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(height: 10),
                Text("Background", style: TextStyle(fontWeight: FontWeight.bold)),
                ListTile(
                  leading: Icon(
                    backgroundExecutionEnabled
                        ? Icons.check_circle_outline
                        : Icons.error_outline,
                    color: backgroundExecutionEnabled
                        ? Colors.green
                        : Colors.orange,
                  ),
                  title: Text(backgroundExecutionEnabled
                      ? "Running in background"
                      : "Not running in background"),
                  subtitle: Text(backgroundExecutionEnabled
                      ? "TTS and playtime keep working while Spark Mini is closed."
                      : (backgroundExecutionError ??
                              "The background service did not start.") +
                          "\nTTS only works while the app is open. Allow notifications for Spark Mini in Android settings, then restart the app."),
                  isThreeLine: !backgroundExecutionEnabled,
                ),

                Text("Community", style: TextStyle(fontWeight: FontWeight.bold)),
                Row(
                  children: [
                    Expanded(
                      child: ListTile(
                        title: Text("Contribute my playtime"),
                        subtitle: Text(
                            "Adds your hours to the community total and puts your EchoVR name on the public leaderboard. Sends an anonymous install ID, your name and a seconds count. The total still shows when this is off."),
                      ),
                    ),
                    Switch(
                      value: settings.getBool('shareGlobalPlaytime') ?? true,
                      onChanged: (bool value) {
                        settings.setBool('shareGlobalPlaytime', value);
                        ref.refresh(sharedPreferencesProvider);
                      },
                    ),
                    SizedBox(width: 20),
                  ],
                ),

                Text("Text-To-Speech (TTS)", style: TextStyle(fontWeight: FontWeight.bold)),
                _buildTTSSwitch(ref, settings, "Enable TTS", "Master toggle for voice alerts", "enableTTS", false, "Text to speech enabled"),
                _buildTTSSwitch(ref, settings, "Player Join", "Announce when a player joins", "ttsPlayerJoin", false, "Cat joined orange", settings.getBool('enableTTS') ?? false),
                _buildTTSSwitch(ref, settings, "Player Leave", "Announce when a player leaves", "ttsPlayerLeave", false, "Cat left orange", settings.getBool('enableTTS') ?? false),
                _buildTTSSwitch(ref, settings, "Player Switch", "Announce when a player switches teams", "ttsPlayerSwitch", false, "Cat switched to blue from orange", settings.getBool('enableTTS') ?? false),
                _buildTTSSwitch(ref, settings, "Game Paused", "Announce pauses and unpauses", "ttsPauses", false, "Orange paused", settings.getBool('enableTTS') ?? false),
                _buildTTSSwitch(ref, settings, "Goals", "Announce when a team scores", "ttsGoals", false, "Orange team scored", settings.getBool('enableTTS') ?? false),
                _buildTTSSwitch(ref, settings, "Goal Distance", "Announce distance thrown on goal", "ttsGoalDistance", false, "23 meters", settings.getBool('enableTTS') ?? false),
                _buildTTSSwitch(ref, settings, "Goal Speed", "Announce disc speed on goal", "ttsGoalSpeed", false, "19 meters per second", settings.getBool('enableTTS') ?? false),
                _buildTTSSwitch(ref, settings, "Throw Speed", "Announce throw speed over 10 m/s", "ttsThrowSpeed", false, "19", settings.getBool('enableTTS') ?? false),
                _buildTTSSwitch(ref, settings, "Joust Time", "Announce joust time at start of round", "ttsJoustTime", false, "Orange 1.8", settings.getBool('enableTTS') ?? false),
                _buildTTSSwitch(ref, settings, "Joust Speed", "Announce top speed during joust", "ttsJoustSpeed", false, "Orange 32 meters per second", settings.getBool('enableTTS') ?? false),
                _buildTTSSwitch(ref, settings, "Max Boost Speed", "Announce max speed when boosting", "ttsMaxBoostSpeed", false, "5 meters per second", settings.getBool('enableTTS') ?? false),
                _buildTTSSwitch(ref, settings, "Tube Exit Speed", "Announce speed exiting the launch tube", "ttsTubeExitSpeed", false, "32 meters per second", settings.getBool('enableTTS') ?? false),
                _buildTTSSwitch(ref, settings, "Rules Changed", "Announce rule changes", "ttsRulesChanged", false, "Cat changed the rules", settings.getBool('enableTTS') ?? false),
                _buildTTSSwitch(ref, settings, "Ping Spike", "Announce when a player's ping spikes", "ttsPingSpike", false, "Cat's ping spiked to 150", settings.getBool('enableTTS') ?? false),
                _buildTTSSwitch(ref, settings, "Server Location", "Announce server location on connect", "ttsServerLocation", false, "Chicago, Illinois", settings.getBool('enableTTS') ?? false),
                _buildTTSSwitch(ref, settings, "Specific Numbers", "Speak numbers with 2 decimal places", "ttsSpecific", false, "18.67", settings.getBool('enableTTS') ?? false),
                Opacity(
                  opacity: (settings.getBool('enableTTS') ?? false) ? 1.0 : 0.4,
                  child: Row(
                    children: [
                      Expanded(
                        child: ListTile(
                          title: Text("Female Voice"),
                          subtitle: Text("Use female Wavenet voice instead of male"),
                          enabled: settings.getBool('enableTTS') ?? false,
                        ),
                      ),
                      Switch(
                        value: settings.getBool('ttsFemaleVoice') ?? false,
                        onChanged: (settings.getBool('enableTTS') ?? false)
                            ? (bool value) {
                                settings.setBool('ttsFemaleVoice', value);
                                ref.refresh(sharedPreferencesProvider);
                                if (value) {
                                  ref.read(ttsServiceProvider).speak("Female voice enabled", force: true);
                                } else {
                                  ref.read(ttsServiceProvider).speak("Male voice enabled", force: true);
                                }
                              }
                            : null,
                      ),
                      SizedBox(width: 20),
                    ],
                  ),
                ),
                Opacity(
                  opacity: (settings.getBool('enableTTS') ?? false) ? 1.0 : 0.4,
                  child: ListTile(
                    enabled: settings.getBool('enableTTS') ?? false,
                    title: Text("TTS Speed: ${(settings.getDouble('ttsSpeed') ?? 1.0).toStringAsFixed(1)}x"),
                    subtitle: Slider(
                      value: settings.getDouble('ttsSpeed') ?? 1.0,
                      min: 0.5,
                      max: 2.0,
                      divisions: 15,
                      label: "${(settings.getDouble('ttsSpeed') ?? 1.0).toStringAsFixed(1)}x",
                      onChanged: (settings.getBool('enableTTS') ?? false)
                          ? (double value) {
                              settings.setDouble('ttsSpeed', value);
                              ref.refresh(sharedPreferencesProvider);
                            }
                          : null,
                      onChangeEnd: (settings.getBool('enableTTS') ?? false)
                          ? (double value) {
                              ref.read(ttsServiceProvider).speak("This is the new speed", force: true);
                            }
                          : null,
                    ),
                  ),
                ),
                Opacity(
                  opacity: (settings.getBool('enableTTS') ?? false) ? 1.0 : 0.4,
                  child: ListTile(
                    enabled: settings.getBool('enableTTS') ?? false,
                    title: Text("TTS Volume: ${((settings.getDouble('ttsVolume') ?? 1.0) * 100).toInt()}%"),
                    subtitle: Slider(
                      value: settings.getDouble('ttsVolume') ?? 1.0,
                      min: 0.0,
                      max: 1.0,
                      divisions: 10,
                      label: "${((settings.getDouble('ttsVolume') ?? 1.0) * 100).toInt()}%",
                      onChanged: (settings.getBool('enableTTS') ?? false)
                          ? (double value) {
                              settings.setDouble('ttsVolume', value);
                              ref.refresh(sharedPreferencesProvider);
                            }
                          : null,
                      onChangeEnd: (settings.getBool('enableTTS') ?? false)
                          ? (double value) {
                              ref.read(ttsServiceProvider).speak("This is the new volume", force: true);
                            }
                          : null,
                    ),
                  ),
                ),
                Opacity(
                  opacity: (settings.getBool('enableTTS') ?? false) ? 1.0 : 0.4,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ElevatedButton(
                        onPressed: (settings.getBool('enableTTS') ?? false)
                            ? () {
                                ref.read(ttsServiceProvider).speak("Text to speech test successful", force: true);
                              }
                            : null,
                        child: Text("Test TTS Sound"),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 10),
              ],
            )
          ]),
        ),

        SizedBox(
          height: 10,
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton.icon(
              icon: Icon(Icons.system_update, size: 18),
              label: Text("Check for Updates"),
              onPressed: () => UpdateService.checkForUpdates(context, silentIfNoUpdate: false),
            ),
            Row(
              children: [
                Text("v$versionNumber"),
                SizedBox(width: 10),
              ],
            ),
          ],
        ),
      ]))
    ]);
  }

  Widget _buildTTSSwitch(
    WidgetRef ref,
    SharedPreferences settings,
    String title,
    String subtitle,
    String key,
    bool defaultValue,
    String previewText, [
    bool enabled = true,
  ]) {
    bool currentValue = settings.getBool(key) ?? defaultValue;
    return Opacity(
      opacity: enabled ? 1.0 : 0.4,
      child: Row(
        children: [
          Expanded(
            child: ListTile(
              title: Text(title),
              subtitle: Text(subtitle),
              enabled: enabled,
            ),
          ),
          Switch(
            value: currentValue,
            onChanged: enabled
                ? (bool value) {
                    settings.setBool(key, value);
                    ref.refresh(sharedPreferencesProvider);
                    if (value && previewText.isNotEmpty) {
                      ref.read(ttsServiceProvider).speak(previewText, force: true);
                    }
                  }
                : null,
          ),
          SizedBox(width: 20),
        ],
      ),
    );
  }
}
