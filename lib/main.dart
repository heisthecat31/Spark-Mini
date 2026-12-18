import 'dart:convert';
import 'dart:developer';
import 'package:desktop_window/desktop_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'Pages/MatchRulesPage.dart';
import 'Pages/OpenSparkLinkScreen.dart';
import 'Model/APIFrame.dart';
import 'Model/ColorSchemes.dart';
import 'Pages/ShareWidget.dart';
import 'Pages/DashboardWidget.dart';
import 'Pages/DebugPage.dart';
import 'Pages/SettingsWidget.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter_background/flutter_background.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'Services/frame_fetcher.dart';
import 'Services/other_api_fetchers.dart';
import 'Services/spark_links.dart';
import 'Services/playtime_service.dart';
import 'Services/tts_service.dart';
import 'Services/update_service.dart';
import 'ReplayWidget.dart';

/// Whether the Android foreground service actually started. TTS and the playtime
/// clock only keep running in the background while this is true.
bool backgroundExecutionEnabled = false;

/// Why it did not start, for display in Settings. Null when it did.
String backgroundExecutionError;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final sharedPreferences = await SharedPreferences.getInstance();

  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    setMaxWindowSize();
  }

  if (Platform.isAndroid) {
    try {
      final androidConfig = FlutterBackgroundAndroidConfig(
        notificationTitle: "Spark Mini",
        notificationText: "Running in background to track stats and TTS",
        notificationImportance: AndroidNotificationImportance.Default,
        notificationIcon: AndroidResource(name: 'launcher_icon', defType: 'mipmap'),
      );
      // initialize() returning false means the user declined a permission it needs.
      // Previously that just fell through silently and background execution was never
      // enabled, so TTS stopped the moment the app left the foreground with nothing
      // to indicate why. Record the outcome so the Settings page can surface it.
      bool hasPermissions =
          await FlutterBackground.initialize(androidConfig: androidConfig);

      if (hasPermissions && !FlutterBackground.isBackgroundExecutionEnabled) {
        backgroundExecutionEnabled =
            await FlutterBackground.enableBackgroundExecution();
      } else {
        backgroundExecutionEnabled =
            FlutterBackground.isBackgroundExecutionEnabled;
      }

      if (!backgroundExecutionEnabled) {
        backgroundExecutionError = hasPermissions
            ? 'Android refused to start the background service.'
            : 'Permission denied. Spark Mini can only run while open.';
      }
    } catch (e) {
      backgroundExecutionError = e.toString();
      print("FlutterBackground error: $e");
    }
  }

  runApp(ProviderScope(
    overrides: [
      // override the previous value with the new object
      sharedPreferencesProvider.overrideWithValue(sharedPreferences),
    ],
    child: MyApp(),
  ));
}

final ipLocationFutureProvider = FutureProvider((ref) async {
  final ip = ref.watch(frameProvider.select((value) => value.sessionip));
  if (ip != '') {
    return await getIPAPI(ip);
  } else {
    return Map<String, dynamic>();
  }
});

final ipLocationResponseProvider = StateProvider<Map<String, dynamic>>((ref) {
  AsyncValue<Map<String, dynamic>> resp = ref.watch(ipLocationFutureProvider);

  return resp.when(
    loading: () => Map<String, dynamic>(),
    error: (err, stack) => Map<String, dynamic>(),
    data: (value) {
      return value;
    },
  );
});

final versionNumberFutureProvider = FutureProvider((ref) async {
  PackageInfo packageInfo = await PackageInfo.fromPlatform();

  String appName = packageInfo.appName;
  String packageName = packageInfo.packageName;
  String version = packageInfo.version;
  String buildNumber = packageInfo.buildNumber;

  return version + "+" + buildNumber;
});

final versionNumberProvider = StateProvider((ref) {
  final f = ref.watch(versionNumberFutureProvider);

  return f.when(data: (data) => data, error: (e1, e2) => "", loading: () => "");
});

final orangeTeamVRMLInfoProvider = StateProvider((ref) {
  return Map<String, dynamic>();
});

final blueTeamVRMLInfoProvider = StateProvider((ref) {
  return Map<String, dynamic>();
});

final inGameProvider = Provider<bool>((ref) {
  return ref.watch(frameProvider.select((frame) => frame != null));
});
final sessionIPProvider = Provider<String>((ref) {
  return ref.watch(frameProvider.select((frame) => frame?.sessionip ?? ""));
});
final sparkLinkProvider = StateProvider<String>((ref) {
  final APIFrame frame = ref.watch(frameProvider);
  final SharedPreferences prefs = ref.watch(sharedPreferencesProvider);
  final orange = ref.watch(orangeTeamVRMLInfoProvider);
  final blue = ref.watch(blueTeamVRMLInfoProvider);
  if (frame != null) {
    return getFormattedLink(
      frame.sessionid,
      prefs.getBool('linkAngleBrackets') ?? true,
      prefs.getInt('linkType') ?? 0,
      prefs.getBool('linkAppendTeamNames') ?? false,
      orange,
      blue,
    );
  } else {
    return "";
  }
});

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError();
});

final echoVRIPProvider = StateProvider<String>((ref) {
  final SharedPreferences prefs = ref.watch(sharedPreferencesProvider);
  final ip = prefs.getString('echoVRIP');
  if (ip == null) {
    return '127.0.0.1';
  } else {
    return ip;
  }
});
final echoVRPortProvider = StateProvider<String>((ref) {
  final SharedPreferences prefs = ref.watch(sharedPreferencesProvider);
  final ip = prefs.getString('echoVRPort');
  if (ip == null) {
    return '6721';
  } else {
    return ip;
  }
});

final frameProvider = StateNotifierProvider<FrameFetcher, APIFrame>((ref) {
  return FrameFetcher(ref);
});

Future setMaxWindowSize() async {
  await DesktopWindow.setWindowSize(Size(560, 870));

  await DesktopWindow.setMinWindowSize(Size(350, 570));
  await DesktopWindow.setMaxWindowSize(Size(800, 1000));
}

class MyApp extends ConsumerWidget {
  // This widget is the root of your application.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(sharedPreferencesProvider);
    ref.watch(ttsServiceProvider); // Keep TTS Service alive
    ref.watch(playtimeServiceProvider); // Keep the playtime clock running

    return MaterialApp(
      title: 'Spark Mini',
      // theme: IgniteTheme.darkTheme,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: settings.getBool('darkMode') ?? true
            ? Brightness.dark
            : Brightness.light,
        colorSchemeSeed: colorSchemes[settings.getInt('colorScheme') ?? 2]
            ['color'],
      ),
      home: MyHomePage(
        title: 'Spark Mini',
        restorationId: 'root',
      ),

      // Provide a function to handle named routes.
      // Use this function to identify the named
      // route being pushed, and create the correct
      // Screen.
      onGenerateRoute: (settings) {
        print(settings.name);

        return MaterialPageRoute(
          builder: (context) {
            return OpenSparkLinkScreen(link: settings.name);
          },
        );
      },
    );
  }
}

class MyHomePage extends StatefulWidget {
  MyHomePage({Key key, this.title, @required this.restorationId})
      : super(key: key);

  final String restorationId;
  final String title;

  @override
  _MyHomePageState createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> with RestorationMixin {
  final RestorableInt _currentPage = RestorableInt(0);

  @override
  String get restorationId => widget.restorationId;

  @override
  void restoreState(RestorationBucket oldBucket, bool initialRestore) {
    registerForRestoration(_currentPage, 'bottom_navigation_tab_index');
  }

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) {
        _checkStoragePermission();
      }
    });
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        UpdateService.checkForUpdates(context, silentIfNoUpdate: true);
      }
    });
  }

  Future<void> _checkStoragePermission() async {
    if (!Platform.isAndroid) return;
    try {
      const channel = MethodChannel('gg.ignitevr.spark_mini/installer');
      final bool hasPermission =
          await channel.invokeMethod('hasStoragePermission') == true;
      if (!hasPermission && mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: Row(
              children: [
                Icon(Icons.folder_special, color: Colors.amber),
                SizedBox(width: 10),
                Text("Storage Permission Required"),
              ],
            ),
            content: Text(
              "Spark Mini requires storage access to record and manage replay files in /sdcard/Spark-mini/replays.\n\n"
              "Please tap 'Grant Permission' below to open settings and allow storage access.",
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                },
                child: Text("Later"),
              ),
              ElevatedButton(
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  try {
                    await channel.invokeMethod('requestStoragePermission');
                  } catch (e) {}
                },
                child: Text("Grant Permission"),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      print("Error checking storage permission: $e");
    }
  }

  @override
  void dispose() {
    _currentPage.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    var bottomNavigationItems = <Widget>[
      NavigationDestination(
          icon: const Icon(Icons.dashboard), label: "Dashboard"),
      NavigationDestination(
          icon: const Icon(Icons.share), label: "Share Match"),
      NavigationDestination(icon: const Icon(Icons.rule), label: "Match Rules"),
      // NavigationDestination(icon: const Icon(Icons.bug_report), label: "Debug"),
      NavigationDestination(icon: const Icon(Icons.replay), label: "Replay Files"),
      // BottomNavigationBarItem(icon: const Icon(Icons.web), label: "Ignite Stats"),
      NavigationDestination(
          icon: const Icon(Icons.settings), label: "Settings"),
    ];

    List<Widget> _tabViews = [
      DashboardWidget(),
      ShareWidget(),
      MatchRulesPage(),
      // DebugPage(),
      ReplayWidget(),
      // IgniteStatsWidget(),
      // ColorPage(Colors.yellow),
      SettingsWidget(),
    ];

    return Scaffold(
      appBar: AppBar(
        // Here we take the value from the MyHomePage object that was created by
        // the App.build method, and use it to set our appbar title.
        title: Text(widget.title),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        centerTitle: true,
        toolbarHeight: 40,
      ),
      body: _tabViews[_currentPage.value],
      bottomNavigationBar: NavigationBar(
        destinations: bottomNavigationItems,
        selectedIndex: _currentPage.value,
        onDestinationSelected: (index) {
          setState(() {
            _currentPage.value = index;
          });
        },
      ),
    );
  }
}

class Settings with ChangeNotifier {
  // String echoVRIP = '127.0.0.1';
  int atlasLinkStyle = 0;
  bool atlasLinkUseAngleBrackets = true;
  bool atlasLinkAppendTeamNames = false;
  bool saveReplays = false;
  String clientName = ''; // doesn't need to notify others usually

  Settings() {
    log('recreate');
    load();
  }

  // void setEchoVRIP(String value) {
  //   echoVRIP = value;
  //   notifyListeners();
  // }

  void setSaveReplays(bool value) {
    saveReplays = value;
    notifyListeners();
    save();
  }

  void setAtlasLinkUseAngleBrackets(bool value) {
    atlasLinkUseAngleBrackets = value;
    notifyListeners();
    save();
  }

  void setAtlasLinkStyle(int value) {
    atlasLinkStyle = value;
    notifyListeners();
    save();
  }

  void setAtlasLinkAppendTeamNames(bool value) {
    atlasLinkAppendTeamNames = value;
    notifyListeners();
    save();
  }

  Future<void> save() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    prefs.setInt('atlasLinkStyle', atlasLinkStyle);
    prefs.setBool('atlasLinkUseAngleBrackets', atlasLinkUseAngleBrackets);
    prefs.setBool('atlasLinkAppendTeamNames', atlasLinkAppendTeamNames);
    prefs.setBool('saveReplays', saveReplays);
  }

  Future<void> load() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    if (prefs.getInt('atlasLinkStyle') != null)
      atlasLinkStyle = prefs.getInt('atlasLinkStyle');
    if (prefs.getBool('atlasLinkUseAngleBrackets') != null)
      atlasLinkUseAngleBrackets = prefs.getBool('atlasLinkUseAngleBrackets');
    if (prefs.getBool('atlasLinkAppendTeamNames') != null)
      atlasLinkAppendTeamNames = prefs.getBool('atlasLinkAppendTeamNames');
    if (prefs.getBool('saveReplays') != null)
      saveReplays = prefs.getBool('saveReplays');
  }
}
