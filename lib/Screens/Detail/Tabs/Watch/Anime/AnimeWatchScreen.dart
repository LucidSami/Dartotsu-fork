import 'package:collection/collection.dart';
import 'package:weebverse/DataClass/Media.dart';
import 'package:weebverse/Screens/Detail/Tabs/Watch/BaseParser.dart';
import 'package:weebverse/Screens/Detail/Tabs/Watch/BaseWatchScreen.dart';
import 'package:weebverse_extension_bridge/weebverse_extension_bridge.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../../../Adaptor/Episode/EpisodeAdaptor.dart';
import '../../../../../Theme/LanguageSwitcher.dart';
import 'AnimeParser.dart';
import 'Widget/BuildChunkSelector.dart';
import 'Widget/ContinueCard.dart';

class AnimeWatchScreen extends StatefulWidget {
  final Media mediaData;

  const AnimeWatchScreen({super.key, required this.mediaData});

  @override
  AnimeWatchScreenState createState() => AnimeWatchScreenState();
}

class AnimeWatchScreenState extends BaseWatchScreen<AnimeWatchScreen> {
  late AnimeParser _viewModel;
  final RxInt _selectedChunkIndex = (-1).obs;
  Map<String, DEpisode>? _lastChunkedEpisodeMap;

  @override
  Media get mediaData => widget.mediaData;

  @override
  BaseParser get viewModel => _viewModel;

  @override
  void initState() {
    super.initState();
    _viewModel = Get.put(AnimeParser(), tag: widget.mediaData.id.toString());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _viewModel.init(widget.mediaData);
    });
  }

  @override
  get widgetList => [_buildEpisodeList()];

  Widget _buildEpisodeList() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildTitle(),
        Obx(
          () {
            var episodeList = _viewModel.episodeList.value;
            if (episodeList == null) {
              return const Center(child: CircularProgressIndicator());
            }

            if (episodeList.isEmpty) {
              if (_viewModel.error.value?.type == ErrorType.Cloudflare) {
                return buildCloudflareErrorCard(context);
              }
              return Center(
                child: Text(
                  (_viewModel.error.value?.message ?? "No episodes found")
                      .split('\n')
                      .first,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              );
            }
            updateEpisodeDetails(episodeList);

            var (chunks, initChunkIndex) = buildChunks(
                context, episodeList, widget.mediaData.userProgress.toString());

            var selectedEpisode = episodeList.values.firstWhereOrNull(
                (element) =>
                    element.episodeNumber ==
                    ((widget.mediaData.userProgress ?? 0) + 1).toString());

            if (!identical(_lastChunkedEpisodeMap, episodeList) ||
                _selectedChunkIndex.value < 0 ||
                _selectedChunkIndex.value >= chunks.length) {
              _lastChunkedEpisodeMap = episodeList;
              _selectedChunkIndex.value = initChunkIndex.value;
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ContinueCard(
                  mediaData: widget.mediaData,
                  episode: selectedEpisode,
                  source: _viewModel.source.value!,
                ),
                ChunkSelector(
                  context,
                  chunks,
                  _selectedChunkIndex,
                  _viewModel.reversed,
                ),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 18),
                  child: Obx(() {
                    var reversed = _viewModel.reversed.value
                        ? chunks
                            .map((element) => element.reversed.toList())
                            .toList()
                        : chunks;
                    final safeIndex = _selectedChunkIndex.value
                        .clamp(0, reversed.isEmpty ? 0 : reversed.length - 1);
                    return EpisodeAdaptor(
                      type: _viewModel.viewType.value,
                      source: _viewModel.source.value!,
                      episodeList: reversed[safeIndex],
                      mediaData: widget.mediaData,
                    );
                  }),
                )
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildTitle() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Obx(
              () => Text(
                getString.episode(_viewModel.episodeList.value?.length ?? 1),
                style: const TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
          ),
          IconButton(
            onPressed: () => _viewModel.settingsDialog(context, mediaData),
            icon: Icon(
              Icons.menu_rounded,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  void updateEpisodeDetails(Map<String, DEpisode> episodeList) {
    _viewModel.applyMetadataToEpisodes(episodeList, widget.mediaData);
  }
}
