import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:spark_mini/main.dart';

import '../Model/APIFrame.dart';
import 'replay_service.dart';

class FrameFetcher extends StateNotifier<APIFrame> {
  FrameFetcher(ref) : super(APIFrame()) {
    // Poll at ~30 FPS (33 ms) to match standard PC Spark echoreplay recording rate
    _timer = Timer.periodic(const Duration(milliseconds: 33), (_) async {
      if (_isFetching) return;
      _isFetching = true;
      try {
        final echoVRIP = ref.read(echoVRIPProvider);
        final echoVRPort = ref.read(echoVRPortProvider);

        final frame = await fetchAPI(echoVRIP, echoVRPort);
        if (frame != null) {
          state = frame;
          ReplayService.instance
              .onNewFrame(state, ref.read(sharedPreferencesProvider));
        } else {
          ReplayService.instance
              .onNewFrame(null, ref.read(sharedPreferencesProvider));
        }
      } finally {
        _isFetching = false;
      }
    });
  }

  Timer _timer;
  bool _isFetching = false;

  // 4. cancel the timer when finished
  @override
  void dispose() {
    _timer.cancel();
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
