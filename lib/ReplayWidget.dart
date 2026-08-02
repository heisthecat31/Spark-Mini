import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

// import 'package:share/share.dart';
// import 'package:esys_flutter_share/esys_flutter_share.dart';

import 'Services/replay_service.dart';
import 'Services/update_service.dart';

class ReplayWidget extends StatefulWidget {
  ReplayWidget({this.replayFilesPath});

  // This widget is the home page of your application. It is stateful, meaning
  // that it has a State object (defined below) that contains fields that affect
  // how it looks.

  // This class is the configuration for the state. It holds the values (in this
  // case the title) provided by the parent (in this case the App widget) and
  // used by the build method of the State. Fields in a Widget subclass are
  // always marked "final".

  // final String restorationId;
  final String replayFilesPath;

  @override
  _ReplayWidget createState() => _ReplayWidget(replayFilesPath);
}

class _ReplayWidget extends State<ReplayWidget> {
  // String directory;
  List filesList = [];
  String replayFilesPath;
  Future<String> _future;
  bool _isReplayViewerInstalled = false;

  // final int atlasLinkStyle;
  // final bool atlasLinkUseAngleBrackets;
  // final bool atlasLinkShowTeamNames;
  // final SharedPreferences prefs;
  // final Settings settings;
  _ReplayWidget(this.replayFilesPath);

  @override
  void initState() {
    super.initState();
    _initPathAndFetch();
  }

  Future<void> _initPathAndFetch() async {
    if (replayFilesPath == null || replayFilesPath.isEmpty) {
      replayFilesPath = await ReplayService.getReplaysFolderPath();
    }
    await _checkReplayViewerInstalled();
    _future = getFileList();
    if (mounted) setState(() {});
  }

  Future<void> _checkReplayViewerInstalled() async {
    if (Platform.isAndroid) {
      try {
        const channel = MethodChannel('gg.ignitevr.spark_mini/installer');
        final res = await channel.invokeMethod('isReplayViewerInstalled');
        _isReplayViewerInstalled = (res == true);
      } catch (e) {
        _isReplayViewerInstalled = false;
      }
    } else {
      _isReplayViewerInstalled = true;
    }
    if (mounted) setState(() {});
  }

  Future<void> deleteFile(String filePath) async {
    try {
      final file = File(filePath);
      await file.delete();
      _future = getFileList();
      setState(() {});
    } catch (e) {}
  }

  Future<String> getFileList() async {
    if (replayFilesPath == null || replayFilesPath.isEmpty) {
      replayFilesPath = await ReplayService.getReplaysFolderPath();
    }
    final myDir = Directory('$replayFilesPath');
    if (!await myDir.exists()) {
      await myDir.create(recursive: true);
    }
    final entities = await myDir.list().toList();
    entities.sort((a, b) {
      try {
        return b.statSync().modified.compareTo(a.statSync().modified);
      } catch (e) {
        return 0;
      }
    });
    filesList = entities;
    return Future.value("Hello World");
  }

  Future<void> _onDeleteButtonPressed(
      String filePath, String fileName, BuildContext context) async {
    Widget cancelButton = TextButton(
      child: Text("Cancel"),
      onPressed: () {
        Navigator.of(context).pop();
      },
    );
    Widget continueButton = TextButton(
      child: Text("Delete"),
      onPressed: () {
        deleteFile(filePath);
        Navigator.of(context).pop();
      },
    );
    // set up the AlertDialog
    AlertDialog alert = AlertDialog(
      title: Text("Delete Replay File?"),
      content: Text("Are you sure you would like to delete " + fileName + "?"),
      actions: [
        cancelButton,
        continueButton,
      ],
    );
    // show the dialog
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return alert;
      },
    );
  }

  Future<void> _onShareButtonPressed(String filePath, String fileName) async {
    print("share button clicked");
    if (!Platform.isWindows && !Platform.isLinux) {
      Share.shareXFiles([XFile(filePath)], text: fileName);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FutureBuilder(
        future: _future,
        builder: (BuildContext context, AsyncSnapshot<String> snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting)
            return const Center(child: const CircularProgressIndicator());

          if (snapshot.hasData) {
            Widget banner;
            if (Platform.isAndroid && !_isReplayViewerInstalled) {
              banner = Card(
                color: Colors.deepOrange.shade900,
                margin: const EdgeInsets.all(8),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, color: Colors.white),
                          SizedBox(width: 8),
                          Text(
                            "VR Replay Viewer Required",
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        "You need EchoTools VR Replay Viewer installed on your Quest to watch replay files in VR.",
                        style: TextStyle(color: Colors.white, fontSize: 14),
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.download),
                        label: const Text("Download & Install Replay Viewer"),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.deepOrange.shade900,
                        ),
                        onPressed: () async {
                          await UpdateService.downloadAndInstallReplayViewer(context);
                          await _checkReplayViewerInstalled();
                        },
                      ),
                    ],
                  ),
                ),
              );
            }

            if (filesList != null && filesList.length > 0) {
              int totalCount = filesList.length + (banner != null ? 1 : 0);
              return ListView.builder(
                padding: const EdgeInsets.all(8),
                itemCount: totalCount,
                itemBuilder: (context, index) {
                  if (banner != null && index == 0) {
                    return banner;
                  }
                  int fileIndex = banner != null ? index - 1 : index;
                  return Card(
                      child: ListTile(
                    title: Text(
                        filesList[fileIndex].path.split('/').last.split('\\').last),
                    subtitle: Text(() {
                      try {
                        final stat = filesList[fileIndex].statSync();
                        return '${stat.modified.toString().substring(0, 19)} - ${(stat.size / 1024).toStringAsFixed(1)} KB';
                      } catch (e) {
                        return '';
                      }
                    }()),
                    onTap: () async {
                      if (Platform.isAndroid) {
                        if (!_isReplayViewerInstalled) {
                          showDialog(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Replay Viewer Required'),
                              content: const Text(
                                  'You need EchoTools VR Replay Viewer installed first to open and watch replay files.\n\nWould you like to download and install it now?'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(ctx).pop(),
                                  child: const Text('Cancel'),
                                ),
                                ElevatedButton(
                                  onPressed: () async {
                                    Navigator.of(ctx).pop();
                                    await UpdateService.downloadAndInstallReplayViewer(context);
                                    await _checkReplayViewerInstalled();
                                  },
                                  child: const Text('Download & Install'),
                                ),
                              ],
                            ),
                          );
                          return;
                        }
                        try {
                          const channel = MethodChannel('gg.ignitevr.spark_mini/installer');
                          final hasPerm = await channel.invokeMethod('hasReplayViewerStoragePermission');
                          if (hasPerm != true) {
                            showDialog(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Replay Viewer Permission Required'),
                                content: const Text(
                                    'EchoTools VR Replay Viewer needs storage permission to open replay files from your headset.\n\nWould you like to open Settings to grant storage permission to Replay Viewer now?'),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.of(ctx).pop(),
                                    child: const Text('Cancel'),
                                  ),
                                  ElevatedButton(
                                    onPressed: () async {
                                      Navigator.of(ctx).pop();
                                      await channel.invokeMethod('requestReplayViewerStoragePermission');
                                    },
                                    child: const Text('Grant Permission'),
                                  ),
                                ],
                              ),
                            );
                            return;
                          }
                          await channel.invokeMethod('launchReplayViewer', {'filePath': filesList[fileIndex].path});
                        } catch (e) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Could not launch VR Replay Viewer: $e')),
                          );
                        }
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('VR Replay Viewer is supported on Quest/Android devices.')),
                        );
                      }
                    },
                    leading: (() {
                      if (!Platform.isWindows && !Platform.isLinux) {
                        return new IconButton(
                          icon: Icon(Icons.share),
                          onPressed: () async {
                            _onShareButtonPressed(
                                filesList[fileIndex].path,
                                filesList[fileIndex]
                                    .path
                                    .split('/')
                                    .last
                                    .split('\\')
                                    .last);
                          },
                        );
                      }
                    }()),
                    trailing: new IconButton(
                      icon: Icon(Icons.delete, color: Colors.redAccent),
                      onPressed: () async {
                        _onDeleteButtonPressed(
                            filesList[fileIndex].path,
                            filesList[fileIndex]
                                .path
                                .split('/')
                                .last
                                .split('\\')
                                .last,
                            context);
                      },
                    ),
                  ));
                },
              );
            } else {
              return SingleChildScrollView(
                child: Column(
                  children: [
                    if (banner != null) banner,
                    Container(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        "No Replay Files Found.\n\nTo record compressed .echoreplay files (~90% storage savings), enable replay file saving in the Settings tab, then join a match.",
                        textScaleFactor: 1.3,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              );
            }
          }
          // return Text('${snapshot.data}');
          else
            return const Text('Some error happened');
        },
      ),
      // body:
      // ListView(
      //     padding: const EdgeInsets.all(8),
      //     children: <Widget>[
      // Card(
      //   child: Column(
      //     mainAxisSize: MainAxisSize.min,
      //     children: <Widget>[
      //       ListTile(
      //         leading: Icon(Icons.camera),
      //         // tileColor: Colors.grey.withOpacity(.2),
      //         title: Text('Spectators'),
      //         subtitle: Text(() {
      //           if (frame.teams[2].players != null) {
      //             return '${frame.teams[2].players.map((p) => p.name)
      //                 .join('\n')}';
      //           } else {
      //             return '';
      //           }
      //         }()),
      //       ),
      //     ],
      //   ),
      // ),
      // Files
      // Card(child:
      /*ListView.builder( //if file/folder list is grabbed, then show here
          padding: const EdgeInsets.all(8),
                    itemCount: filesList.length,
                    itemBuilder: (context, index) {
                      return Card(
                          child: ListTile(
                            title: Text(filesList[index].path
                                .split('/')
                                .last),
                            leading: new IconButton(
                              icon: Icon(Icons.share),
                                onPressed: () async {
                                  _onShareButtonPressed(filesList[index].path,filesList[index].path.split('/').last);
                                  //Share.text('my text title', 'This is my text to share with other applications.', 'text/plain');
                                },
                            ),
                            trailing: new IconButton(
                              icon: Icon(Icons.delete, color: Colors.redAccent),
                              onPressed: () async {
                                _onDeleteButtonPressed(filesList[index].path, filesList[index].path.split('/').last, context);
                                //Share.text('my text title', 'This is my text to share with other applications.', 'text/plain');
                              },
                            ),
                          )
                      );
                    },
                  )*/
      // child: ListView.builder(Icon(Icons.file_present)
      //     itemCount: file.length,
      //     itemBuilder: (BuildContext context, int index) {
      //       return Text(file[index].toString());
      //     }),
      // ),
      // ]),
      // floatingActionButton: Consumer<Settings>(
      //   builder: (context, settings, child) => FloatingActionButton(
      //     onPressed: () {},
      //     child: const Icon(Icons.refresh),
      //     tooltip: "Refresh Data",
      //   ),
      // ),
    );

/*// Make New Function
  void _listofFiles() async {
    // setState(() {
    //   file = Directory("$directory/resume/").listSync();  //use your folder name insted of resume.
    // });
  }
  /// <summary>
  /// This method is based on the python code that is used in the VRML Discord bot for calculating server score.
  /// </summary>
  /// <returns>The server score</returns>
  static double calculateServerScore(
      List<int> bluePings, List<int> orangePings) {
    // configurable parameters for tuning
    int min_ping = 10; // you don't lose points for being higher than this value
    int max_ping = 150; // won't compute if someone is over this number
    int ping_threshold =
        100; // you lose extra points for being higher than this

    // points_distribution dictates how many points come from each area:
    //   0 - difference in sum of pings between teams
    //   1 - within-team variance
    //   2 - overall server variance
    //   3 - overall high/low pings for server
    List<int> points_distribution = [30, 30, 30, 10];

    // determine max possible server/team variance and max possible sum diff,
    // given the min/max allowable ping
    double max_server_var = variance([
      min_ping,
      min_ping,
      min_ping,
      min_ping,
      max_ping,
      max_ping,
      max_ping,
      max_ping
    ]);
    double max_team_var = variance([min_ping, min_ping, max_ping, max_ping]);
    int max_sum_diff = (4 * max_ping) - (4 * min_ping);

    // sanity check for ping values
    if (bluePings == null ||
        bluePings.length == 0 ||
        orangePings == null ||
        orangePings.length == 0) {
      // Console.WriteLine("No player's ping can be over 150.");
      return -1;
    }
    if (bluePings.reduce(max) > max_ping ||
        orangePings.reduce(max) > max_ping) {
      // Console.WriteLine("No player's ping can be over 150.");
      return -1;
    }

    // calculate points for sum diff
    int blueSum = bluePings.reduce((a, b) => a + b);
    int orangeSum = orangePings.reduce((a, b) => a + b);
    int sum_diff = (blueSum - orangeSum).abs();

    double sum_points =
        (1 - (sum_diff / max_sum_diff)) * points_distribution[0];

    // calculate points for team variances
    double blueVariance = variance(bluePings);
    double orangeVariance = variance(orangePings);

    double mean_var = (blueVariance + orangeVariance) / 2;
    double team_points =
        (1 - (mean_var / max_team_var)) * points_distribution[1];

    // calculate points for server variance
    List<int> bothPings = new List.from(bluePings)..addAll(orangePings);

    double server_var = variance(bothPings);

    double server_points =
        (1 - (server_var / max_server_var)) * points_distribution[2];

    // calculate points for high/low ping across server
    double hilo = ((blueSum + orangeSum) - (min_ping * 8)) /
        ((ping_threshold * 8) - (min_ping * 8));

    double hilo_points = (1 - hilo) * points_distribution[3];

    // add up points
    double finalScore = sum_points + team_points + server_points + hilo_points;

    return finalScore;
  }

  static double variance(List<int> values) {
    double avg = values.reduce((a, b) => a + b) / values.length;
    return values.map((v) => (v - avg) * (v - avg)).reduce((a, b) => a + b);
  }*/
  }
}
