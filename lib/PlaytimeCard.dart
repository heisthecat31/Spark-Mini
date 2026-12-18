import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'Services/playtime_service.dart';

/// Session / all-time / community playtime, mirroring the Session card on PC Spark.
///
/// Watches the service rather than owning any timing itself, so it keeps working
/// while the widget is off screen — the clock lives in [PlaytimeService].
class PlaytimeCard extends ConsumerWidget {
  const PlaytimeCard({Key key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playtime = ref.watch(playtimeServiceProvider);
    final theme = Theme.of(context);
    final dim = theme.textTheme.bodySmall?.color?.withOpacity(0.7);

    Widget row(String label, String value, {String tooltip}) {
      final line = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(label, style: TextStyle(fontSize: 13, color: dim)),
            Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
      return tooltip == null ? line : Tooltip(message: tooltip, child: line);
    }

    return Card(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Playtime',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          ),
          row('This session', formatPlaytime(playtime.sessionSeconds)),
          row('All time', formatAllTimePlaytime(playtime.allTimeSeconds)),
          const Divider(height: 1),
          row(
            'Everyone on Spark',
            playtime.globalSeconds == null
                ? '--'
                : formatGlobalPlaytime(playtime.globalSeconds),
            tooltip: 'Total playtime across everyone running Spark.\n'
                'Contribute yours from Settings.',
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
