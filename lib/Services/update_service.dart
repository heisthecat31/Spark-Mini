import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

class UpdateService {
  static const MethodChannel _channel = MethodChannel('gg.ignitevr.spark_mini/installer');
  static const String _latestReleaseUrl = 'https://api.github.com/repos/heisthecat31/Spark-Mini/releases/latest';
  static const String _allReleasesUrl = 'https://api.github.com/repos/heisthecat31/Spark-Mini/releases';
  static const String _replayViewerReleaseUrl = 'https://api.github.com/repos/heisthecat31/Spark-Mini/releases/tags/ReplayViewer';

  /// Dynamic version comparator ported from EchoVRDataInstaller.
  /// Compares any semantic version string without hardcoded numbers.
  static bool isNewVersion(String current, String remote) {
    String currentVersion = current.replaceAll(RegExp(r'[^0-9.]'), '');
    String remoteVersion = remote.replaceAll(RegExp(r'[^0-9.]'), '');

    if (currentVersion.isEmpty || remoteVersion.isEmpty) {
      return false;
    }

    List<String> currentParts = currentVersion.split('.');
    List<String> remoteParts = remoteVersion.split('.');

    int length = currentParts.length > remoteParts.length
        ? currentParts.length
        : remoteParts.length;

    for (int i = 0; i < length; i++) {
      int currentPart = i < currentParts.length ? int.tryParse(currentParts[i]) ?? 0 : 0;
      int remotePart = i < remoteParts.length ? int.tryParse(remoteParts[i]) ?? 0 : 0;

      if (remotePart > currentPart) {
        return true;
      }
      if (remotePart < currentPart) {
        return false;
      }
    }
    return false;
  }

  /// Checks GitHub releases for an update. Can be run silently in background on launch,
  /// or interactively from Settings.
  static Future<void> checkForUpdates(BuildContext context, {bool silentIfNoUpdate = false}) async {
    try {
      PackageInfo packageInfo = await PackageInfo.fromPlatform();
      String currentVersion = packageInfo.version;

      http.Response response = await http.get(
        Uri.parse(_latestReleaseUrl),
        headers: {'User-Agent': 'Spark-Mini'},
      ).timeout(const Duration(seconds: 10));

      Map<String, dynamic> releaseData;
      if (response.statusCode == 200) {
        releaseData = jsonDecode(response.body);
      } else {
        // Fallback to releases list in case latest is marked pre-release
        http.Response listResp = await http.get(
          Uri.parse(_allReleasesUrl),
          headers: {'User-Agent': 'Spark-Mini'},
        ).timeout(const Duration(seconds: 10));

        if (listResp.statusCode == 200) {
          List<dynamic> releases = jsonDecode(listResp.body);
          if (releases.isNotEmpty) {
            releaseData = releases.first;
          }
        }
      }

      if (releaseData == null) {
        if (!silentIfNoUpdate && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not check for updates from GitHub.')),
          );
        }
        return;
      }

      String remoteVerName = releaseData['tag_name'] ?? releaseData['name'] ?? '';
      String notes = releaseData['body'] ?? 'A new version of Spark Mini is available!';

      String downloadUrl = '';
      if (releaseData['assets'] != null) {
        for (var asset in releaseData['assets']) {
          String assetName = asset['name'] ?? '';
          String lowerName = assetName.toLowerCase();
          if (lowerName.endsWith('.apk') && !lowerName.contains('replay') && !lowerName.contains('viewer')) {
            downloadUrl = asset['browser_download_url'] ?? '';
            break;
          }
        }
      }

      if (downloadUrl.isEmpty) {
        if (!silentIfNoUpdate && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No APK release found on GitHub.')),
          );
        }
        return;
      }

      if (isNewVersion(currentVersion, remoteVerName)) {
        if (context.mounted) {
          _showUpdateDialog(context, remoteVerName, notes, downloadUrl);
        }
      } else {
        if (!silentIfNoUpdate && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Spark Mini is up to date (v$currentVersion).')),
          );
        }
      }
    } catch (e) {
      if (!silentIfNoUpdate && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Update check failed: $e')),
        );
      }
    }
  }

  static void _showUpdateDialog(BuildContext context, String version, String notes, String downloadUrl) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.system_update, color: Colors.blueAccent),
            const SizedBox(width: 10),
            Expanded(child: Text('Update Available ($version)')),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'A new version of Spark Mini is available on GitHub!',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Text(
                notes.isNotEmpty ? notes : 'No release notes provided.',
                style: const TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Later'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              _downloadAndInstall(context, downloadUrl, version);
            },
            icon: const Icon(Icons.download),
            label: const Text('Download & Install'),
          ),
        ],
      ),
    );
  }

  static Future<void> _downloadAndInstall(BuildContext context, String downloadUrl, String version) async {
    final ValueNotifier<double> progressNotifier = ValueNotifier<double>(0.0);
    final ValueNotifier<String> statusNotifier = ValueNotifier<String>('Starting download...');

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text('Updating to $version'),
        content: ValueListenableBuilder<double>(
          valueListenable: progressNotifier,
          builder: (context, progress, _) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LinearProgressIndicator(value: progress > 0 ? progress : null),
                const SizedBox(height: 15),
                ValueListenableBuilder<String>(
                  valueListenable: statusNotifier,
                  builder: (context, status, _) => Text(status),
                ),
              ],
            );
          },
        ),
      ),
    );

    try {
      final client = http.Client();
      final request = http.Request('GET', Uri.parse(downloadUrl));
      final response = await client.send(request);

      final totalBytes = response.contentLength ?? 0;
      int downloadedBytes = 0;

      Directory dir = await getExternalStorageDirectory() ?? await getTemporaryDirectory();
      File file = File('${dir.path}/spark_mini_update.apk');
      if (file.existsSync()) {
        file.deleteSync();
      }

      final sink = file.openWrite();

      await response.stream.listen(
        (chunk) {
          sink.add(chunk);
          downloadedBytes += chunk.length;
          if (totalBytes > 0) {
            double prog = downloadedBytes / totalBytes;
            progressNotifier.value = prog;
            int pct = (prog * 100).toInt();
            statusNotifier.value = 'Downloading update: $pct%';
          } else {
            int mb = (downloadedBytes / (1024 * 1024)).toInt();
            statusNotifier.value = 'Downloading update: ${mb}MB';
          }
        },
      ).asFuture();

      await sink.close();
      client.close();

      statusNotifier.value = 'Launching installer...';
      await Future.delayed(const Duration(milliseconds: 500));

      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop(); // Close progress dialog
      }

      // Launch native Android installer via MethodChannel
      await _channel.invokeMethod('installApk', {'filePath': file.path});

    } catch (e) {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Update failed: $e')),
        );
      }
    }
  }

  /// Downloads and installs the VR Replay Viewer APK from the latest GitHub release.
  static Future<void> downloadAndInstallReplayViewer(BuildContext context) async {
    try {
      http.Response response = await http.get(
        Uri.parse(_replayViewerReleaseUrl),
        headers: {'User-Agent': 'Spark-Mini'},
      ).timeout(const Duration(seconds: 10));

      Map<String, dynamic> releaseData;
      if (response.statusCode == 200) {
        releaseData = jsonDecode(response.body);
      } else {
        http.Response listResp = await http.get(
          Uri.parse(_allReleasesUrl),
          headers: {'User-Agent': 'Spark-Mini'},
        ).timeout(const Duration(seconds: 10));
        if (listResp.statusCode == 200) {
          List<dynamic> releases = jsonDecode(listResp.body);
          for (var r in releases) {
            if (r['tag_name'] == 'ReplayViewer') {
              releaseData = r;
              break;
            }
          }
        }
      }

      String downloadUrl = '';
      String apkName = 'ReplayViewer.apk';
      if (releaseData != null && releaseData['assets'] != null) {
        for (var asset in releaseData['assets']) {
          String name = asset['name'] ?? '';
          if ((name.toLowerCase().contains('replay') || name.toLowerCase().contains('viewer')) &&
              name.toLowerCase().endsWith('.apk')) {
            downloadUrl = asset['browser_download_url'];
            apkName = name;
            break;
          }
        }
      }

      if (downloadUrl.isEmpty) {
        downloadUrl = 'https://github.com/heisthecat31/Spark-Mini/releases/download/ReplayViewer/ReplayViewer.apk';
      }

      if (downloadUrl.isEmpty) {
        if (context.mounted) {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Replay Viewer Not Found'),
              content: const Text(
                  'Could not find a Replay Viewer APK in the latest GitHub release.\n\nPlease check the Spark-Mini GitHub releases page to download and install ReplayViewer.apk manually.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        }
        return;
      }

      final progressNotifier = ValueNotifier<double>(0.0);
      final statusNotifier = ValueNotifier<String>('Starting download...');

      if (!context.mounted) return;

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text('Installing $apkName'),
          content: ValueListenableBuilder<double>(
            valueListenable: progressNotifier,
            builder: (context, progress, _) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LinearProgressIndicator(value: progress > 0 ? progress : null),
                  const SizedBox(height: 15),
                  ValueListenableBuilder<String>(
                    valueListenable: statusNotifier,
                    builder: (context, status, _) => Text(status),
                  ),
                ],
              );
            },
          ),
        ),
      );

      final client = http.Client();
      final request = http.Request('GET', Uri.parse(downloadUrl));
      final dlResponse = await client.send(request);

      final totalBytes = dlResponse.contentLength ?? 0;
      int downloadedBytes = 0;

      Directory dir = await getExternalStorageDirectory() ?? await getTemporaryDirectory();
      File file = File('${dir.path}/$apkName');
      if (file.existsSync()) {
        file.deleteSync();
      }

      final sink = file.openWrite();

      await dlResponse.stream.listen(
        (chunk) {
          sink.add(chunk);
          downloadedBytes += chunk.length;
          if (totalBytes > 0) {
            double prog = downloadedBytes / totalBytes;
            progressNotifier.value = prog;
            int pct = (prog * 100).toInt();
            statusNotifier.value = 'Downloading Replay Viewer: $pct%';
          } else {
            int mb = (downloadedBytes / (1024 * 1024)).toInt();
            statusNotifier.value = 'Downloading Replay Viewer: ${mb}MB';
          }
        },
      ).asFuture();

      await sink.close();
      client.close();

      statusNotifier.value = 'Launching installer...';
      await Future.delayed(const Duration(milliseconds: 500));

      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }

      await _channel.invokeMethod('installApk', {'filePath': file.path});
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to download Replay Viewer: $e')),
        );
      }
    }
  }
}
