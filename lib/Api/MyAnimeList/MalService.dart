import 'package:weebverse/Api/MyAnimeList/Mal.dart';
import 'package:weebverse/Services/Screens/BaseAnimeScreen.dart';
import 'package:weebverse/Services/Screens/BaseHomeScreen.dart';
import 'package:weebverse/Services/Screens/BaseMangaScreen.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';

import '../../Services/BaseServiceData.dart';
import '../../Services/MediaService.dart';
import '../../Services/Screens/BaseLoginScreen.dart';
import '../../Services/Screens/BaseSearchScreen.dart';
import '../../Theme/LanguageSwitcher.dart';
import '../../Widgets/CustomBottomDialog.dart';
import '../../DataClass/Media.dart';
import 'MalListEditor.dart';
import 'Screen/MalAnimeScreen.dart';
import 'Screen/MalHomeScreen.dart';
import 'Screen/MalMangaScreen.dart';
import 'Screen/MalSearchScreen.dart';

class MalService extends MediaService {
  MalService() {
    Mal.getSavedToken();
  }

  @override
  String get getName => getString.mal;

  @override
  String get iconPath => "assets/svg/mal.svg";

  @override
  BaseServiceData get data => Mal;

  late final BaseAnimeScreen _animeScreen =
      Get.put(MalAnimeScreen(Mal), tag: "MalAnimeScreen", permanent: true);

  @override
  BaseAnimeScreen get animeScreen => _animeScreen;

  late final BaseHomeScreen _homeScreen =
      Get.put(MalHomeScreen(Mal), tag: "MalHomeScreen", permanent: true);

  @override
  BaseHomeScreen get homeScreen => _homeScreen;

  late final BaseMangaScreen _mangaScreen =
      Get.put(MalMangaScreen(Mal), tag: "MalMangaScreen", permanent: true);

  @override
  BaseMangaScreen get mangaScreen => _mangaScreen;

  @override
  BaseLoginScreen get loginScreen =>
      Get.put(MalLoginScreen(Mal), tag: "MalLoginScreen");

  @override
  BaseSearchScreen get searchScreen => MalSearchScreen(Mal);

  @override
  void compactListEditor(BuildContext context, Media media) =>
      showCustomBottomDialog(
          context, MalListEditorDialog(media: media, isCompact: true));

  @override
  void listEditor(BuildContext context, Media media) => showCustomBottomDialog(
      context, MalListEditorDialog(media: media, isCompact: false));
}

class MalLoginScreen extends BaseLoginScreen {
  final MalController Mal;

  MalLoginScreen(this.Mal);

  @override
  void login(BuildContext context) => Mal.login(context);
}
