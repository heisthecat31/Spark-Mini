import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:spark_mini/main.dart';

import '../Model/APIFrame.dart';
import 'replay_service.dart';

class FrameFetcher extends StateNotifier<APIFrame> {
  final Ref _ref;

  FrameFetcher(this._ref) : super(APIFrame()) {
    _scheduleNextFetch();
  }

  Timer _timer;
  bool _isFetching = false;
  bool _disposed = false;

  void _scheduleNextFetch() {
    if (_disposed) return;

    final prefs = _ref.read(sharedPreferencesProvider);
    final saveReplays = prefs.getBool('saveReplays') ?? false;
    // When recording replays, poll at 33ms (~30 FPS).
    // Otherwise poll at 100ms (10 FPS) to prevent Quest CPU/network flooding
    // which causes Echo VR in-game menu/button freezes.
    final delayMs = saveReplays ? 33 : 100;

    _timer = Timer(Duration(milliseconds: delayMs), () async {
      if (_disposed) return;
      if (!_isFetching) {
        _isFetching = true;
        try {
          final echoVRIP = _ref.read(echoVRIPProvider);
          final echoVRPort = _ref.read(echoVRPortProvider);

          final frame = await fetchAPI(echoVRIP, echoVRPort);
          if (_disposed) return;
          if (frame != null) {
            state = frame;
            ReplayService.instance
                .onNewFrame(state, _ref.read(sharedPreferencesProvider));
          } else {
            ReplayService.instance
                .onNewFrame(null, _ref.read(sharedPreferencesProvider));
          }
        } finally {
          _isFetching = false;
        }
      }
      _scheduleNextFetch();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }

  Future<APIFrame> fetchAPI(echoVRIP, echoVRPort) async {
    try {
      final response = await http
          .get(Uri.http('$echoVRIP:$echoVRPort', 'session'))
          .timeout(const Duration(milliseconds: 250))
          .onError((error, stackTrace) => null);
      if (response != null) {
        if (response.statusCode == 200 || response.statusCode == 500) {
          // If the server did return a 200 OK response,
          // then parse the JSON.
          try {
            var newFrame = APIFrame.fromJson(jsonDecode(response.body));

            return newFrame;
          } catch (e) {
            print(e);
            return null;
          }
        } else if (response.statusCode == 404) {
          // var newFrame = APIFrame();
          // newFrame.err_code = -7;
          // return newFrame;
        }
      }
    } catch (e) {
      print(e);
      return null;
    }
    return null;
  }
}
