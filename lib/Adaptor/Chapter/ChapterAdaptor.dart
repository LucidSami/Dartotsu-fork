import 'package:weebverse_extension_bridge/weebverse_extension_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:get/get.dart';

import '../../Animation/ScaleAnimation.dart';
import '../../DataClass/Media.dart';
import '../../Functions/Function.dart';
import '../../Screens/Detail/Tabs/Watch/Functions/CloudflareHelper.dart';
import '../../Screens/Manga/MangaReader/Reader.dart';
import '../../Screens/Manga/NovelReader/Novelreader.dart';
import '../../Widgets/CustomBottomDialog.dart';
import 'ChapterCompactViewHolder.dart';
import 'ChapterListViewHolder.dart';

class ChapterAdaptor extends StatefulWidget {
  final int type;
  final Source source;
  final List<DEpisode> chapterList;
  final Media mediaData;
  final VoidCallback? onEpisodeClick;

  const ChapterAdaptor({
    super.key,
    required this.type,
    required this.source,
    required this.chapterList,
    required this.mediaData,
    this.onEpisodeClick,
  });

  @override
  ChapterAdaptorState createState() => ChapterAdaptorState();
}

class ChapterAdaptorState extends State<ChapterAdaptor> {
  late List<DEpisode> chapterList;

  @override
  void initState() {
    super.initState();
    chapterList = widget.chapterList;
  }

  @override
  void didUpdateWidget(ChapterAdaptor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chapterList != widget.chapterList) {
      chapterList = widget.chapterList;
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (widget.type) {
      case 0:
        return _buildListLayout();
      case 1:
        return _buildCompactView();
      default:
        return _buildListLayout();
    }
  }

  Widget _buildListLayout() {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      child: Container(
        constraints: const BoxConstraints(maxHeight: double.infinity),
        child: ListView.builder(
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          itemCount: chapterList.length,
          itemBuilder: (context, index) {
            return GestureDetector(
                  onTap: () => onChapterClick(
                    context,
                    chapterList[index],
                    widget.source,
                    widget.mediaData,
                    widget.onEpisodeClick,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: ChapterListView(
                      chapter: chapterList[index],
                      mediaData: widget.mediaData,
                    ),
                  ),
                )
                .animate()
                .slide(
                  begin: const Offset(0, -1),
                  end: Offset.zero,
                  curve: Curves.easeInOut,
                  duration: const Duration(milliseconds: 200),
                )
                .scale(
                  begin: const Offset(0.1, 0.1),
                  end: const Offset(1.0, 1.0),
                  curve: Curves.easeInOut,
                  duration: const Duration(milliseconds: 400),
                );
          },
        ),
      ),
    );
  }

  Widget _buildCompactView() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final parentWidth = constraints.maxWidth;
        var crossAxisCount = (parentWidth / 82).floor();
        if (crossAxisCount < 1) crossAxisCount = 1;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 500),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: 16.0,
              horizontal: 16.0,
            ),
            child: StaggeredGrid.count(
              crossAxisCount: crossAxisCount,
              children: List.generate(chapterList.length, (index) {
                return SlideAndScaleAnimation(
                  initialScale: 0.0,
                  finalScale: 1.0,
                  initialOffset: const Offset(1.0, 0.0),
                  finalOffset: Offset.zero,
                  duration: const Duration(milliseconds: 200),
                  child: GestureDetector(
                    onTap: () => onChapterClick(
                      context,
                      chapterList[index],
                      widget.source,
                      widget.mediaData,
                      widget.onEpisodeClick,
                    ),
                    onLongPress: () {},
                    child: SizedBox(
                      width: 82,
                      height: 82,
                      child: ChapterCompactView(
                        chapter: chapterList[index],
                        mediaData: widget.mediaData,
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        );
      },
    );
  }
}

Future<void> onChapterClick(
  BuildContext context,
  DEpisode chapter,
  Source source,
  Media mediaData,
  VoidCallback? onChapterClick, {
  bool replaceCurrentRoute = false,
}) async {
  final isNovel = isNovelMedia(mediaData, source);
  final navigator = Navigator.of(context);
  var dialogOpen = true;

  void showLoadingDialog() {
    if (!context.mounted) return;
    dialogOpen = true;
    showCustomBottomDialog(
      context,
      const CustomBottomDialog(
        viewList: [Center(child: CircularProgressIndicator())],
      ),
    );
  }

  void closeLoadingDialog() {
    if (dialogOpen && navigator.canPop()) {
      dialogOpen = false;
      navigator.pop();
    }
  }

  showLoadingDialog();

  Future<T?> runWithCloudflareRetry<T>(Future<T> Function() loader) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await loader();
      } catch (e) {
        if (attempt == 0 && CloudflareHelper.isCloudflareError(e)) {
          closeLoadingDialog();
          final challengeUrl = CloudflareHelper.extractChallengeUrl(
            e,
            fallbackUrl: chapter.url,
            baseUrl: source.baseUrl,
          );
          final bypassContext = context.mounted ? context : Get.context;
          if (challengeUrl != null &&
              challengeUrl.isNotEmpty &&
              bypassContext != null &&
              bypassContext.mounted) {
            final solved = await CloudflareHelper.openBypass(
              bypassContext,
              url: challengeUrl,
              title: source.name,
            );
            if (solved && context.mounted) {
              showLoadingDialog();
              continue;
            }
          }
        }
        rethrow;
      }
    }
    return null;
  }

  void pushTarget(Widget targetWidget) {
    final route = MaterialPageRoute(builder: (_) => targetWidget);
    if (replaceCurrentRoute) {
      navigator.pushReplacement(route);
    } else {
      navigator.push(route);
    }
  }

  if (isNovel) {
    try {
      final content = await runWithCloudflareRetry(
        () => source.methods.getNovelContent(chapter),
      );
      closeLoadingDialog();
      if (!context.mounted) return;

      onChapterClick?.call();

      if (content == null || content.isEmpty) {
        snackString("Failed to load chapter content");
        return;
      }

      pushTarget(
        NovelReader(
          media: mediaData,
          currentChapter: chapter,
          htmlContent: content,
          source: source,
        ),
      );
    } catch (e) {
      closeLoadingDialog();
      snackString("Error loading novel content: $e");
    }
  } else {
    try {
      final pages = await runWithCloudflareRetry(
        () => source.methods.getPageList(chapter),
      );
      closeLoadingDialog();
      if (!context.mounted) return;

      onChapterClick?.call();

      if (pages == null ||
          pages.isEmpty ||
          pages.every((p) => p.url.trim().isEmpty)) {
        snackString("No readable pages found for this chapter");
        return;
      }

      pushTarget(
        MediaReader(
          media: mediaData,
          currentChapter: chapter,
          pages: pages,
          source: source,
        ),
      );
    } catch (e) {
      closeLoadingDialog();
      snackString("Error loading pages: $e");
    }
  }
}
