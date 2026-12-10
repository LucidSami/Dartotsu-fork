import 'dart:convert';

import 'package:weebverse/DataClass/Media.dart';
import 'package:weebverse/Functions/Function.dart';
import 'package:weebverse/Functions/string_extensions.dart';
import 'package:weebverse/Services/Api/Mutations.dart';
import 'package:flutter/cupertino.dart';
import '../../Preferences/PrefManager.dart';
import '../../Services/ApiCacheManager.dart';

import 'Anilist.dart';
import 'Data/data.dart';
import 'Data/fuzzyData.dart';

part 'AnilistMutations/DeleteFromList.dart';

part 'AnilistMutations/SetProgress.dart';

part 'AnilistMutations/SetUserList.dart';

part 'AnilistMutations/ToggleFavourite.dart';

class AnilistMutations extends Mutations {
  final Future<T?> Function<T>(
    String query, {
    String variables,
    bool force,
    bool useToken,
    bool show,
  }) executeQuery;

  AnilistMutations(this.executeQuery);

  @override
  Future<void> editList(Media media, {List<String>? customList}) async {
    ApiCacheManager.instance.invalidate('anilist_home_page');
    await _editList(media, customList: customList);
    Refresh.activity[RefreshId.Anilist.homePage]?.value = true;
    Refresh.activity[RefreshId.Anilist.homePage]?.refresh();
    Refresh.activity[media.id]?.value = true;
    Refresh.activity[media.id]?.refresh();
  }

  @override
  Future<void> deleteFromList(Media media) async {
    ApiCacheManager.instance.invalidate('anilist_home_page');
    await _deleteFromList(media);
    Refresh.activity[RefreshId.Anilist.homePage]?.value = true;
    Refresh.activity[RefreshId.Anilist.homePage]?.refresh();
    Refresh.activity[media.id]?.value = true;
    Refresh.activity[media.id]?.refresh();
  }

  @override
  Future<void> setProgress(Media media, String episode) async {
    ApiCacheManager.instance.invalidate('anilist_home_page');
    await _setProgress(media, episode);
    Refresh.activity[RefreshId.Anilist.homePage]?.value = true;
    Refresh.activity[RefreshId.Anilist.homePage]?.refresh();
    Refresh.activity[media.id]?.value = true;
    Refresh.activity[media.id]?.refresh();
  }

  @override
  Future<bool> toggleFavourite(Media media) async {
    return await _toggleFavourite(media);
  }
}
