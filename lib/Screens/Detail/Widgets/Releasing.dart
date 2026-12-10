import 'package:weebverse/DataClass/Media.dart';
import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';
import '../../../Theme/LanguageSwitcher.dart';
import '../../../Theme/Colors.dart';
import '../../../Theme/ThemeProvider.dart';
import 'Countdown.dart';

List<Widget> releasingIn(Media mediaData, BuildContext context) {
  var theme = Provider.of<ThemeNotifier>(context);
  final nowSec = DateTime.now().millisecondsSinceEpoch / 1000;
  final rawTime = mediaData.anime?.nextAiringEpisodeTime;
  final targetSec = rawTime != null
      ? (rawTime > 10000000000 ? (rawTime / 1000) : rawTime.toDouble())
      : null;
  final bool isUpcoming = targetSec != null && (targetSec - nowSec) > 0;
  final bool withinRange = targetSec != null && (targetSec - nowSec) <= 86400 * 28;
  final bool isManga = mediaData.manga != null ||
      mediaData.format?.toUpperCase() == 'MANGA' ||
      mediaData.format?.toUpperCase() == 'NOVEL' ||
      mediaData.format?.toUpperCase() == 'ONE_SHOT';
  final bool isFinished = mediaData.status?.toUpperCase() == 'FINISHED' ||
      mediaData.status?.toUpperCase() == 'CANCELLED';

  final bool show = !isManga &&
      !isFinished &&
      mediaData.anime?.nextAiringEpisode != null &&
      isUpcoming &&
      withinRange;
  return [
    if (show) ...[
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              getString.nextEpisodeRelease(mediaData.anime!.nextAiringEpisode! + 1),
              style: TextStyle(
                color: theme.isDarkMode ? fgDark : fgLight,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CountdownWidget(
            nextAiringEpisodeTime: mediaData.anime!.nextAiringEpisodeTime!,
          ),
        ],
      ),
      const SizedBox(height: 12),
    ],
  ];
}
