import 'package:flutter/material.dart';

import '../Preferences/PrefManager.dart';

class ThemeNotifier extends ChangeNotifier {
  bool _isDarkMode = true;
  bool _isOled = true;
  String _theme = 'saikou';
  bool _useMaterialYou = false;
  bool _useCustomColor = false;
  int _customColor = 0xFFFF007F;

  bool get isDarkMode => _isDarkMode;

  bool get isOled => _isOled;

  String get theme => _theme;

  bool get useMaterialYou => _useMaterialYou;

  bool get useCustomColor => _useCustomColor;

  int get customColor => _customColor;

  ThemeNotifier() {
    _initialize();
  }

  void _initialize() {
    final darkMode = loadData(PrefName.isDarkMode);
    _isOled = loadData(PrefName.isOled);

    if (_isOled) {
      _isDarkMode = true;
      if (darkMode != 1) {
        saveData(PrefName.isDarkMode, 1);
      }
    } else if (darkMode == 0) {
      final isDark =
          WidgetsBinding.instance.platformDispatcher.platformBrightness ==
              Brightness.dark;
      _isDarkMode = isDark;
      saveData(PrefName.isDarkMode, isDark ? 1 : 2);
    } else {
      _isDarkMode = darkMode == 1;
    }

    _theme = loadData(PrefName.theme);
    _useMaterialYou = loadData(PrefName.useMaterialYou);
    _useCustomColor = loadData(PrefName.useCustomColor);
    _customColor = loadData(PrefName.customColor);
    notifyListeners();
  }

  Future<void> setDarkMode(bool isDarkMode) async {
    _isDarkMode = isDarkMode;
    saveData(PrefName.isDarkMode, _isDarkMode ? 1 : 2);
    if (!isDarkMode) {
      _isOled = false;
      saveData(PrefName.isOled, false);
    }
    notifyListeners();
  }

  Future<void> setOled(bool isOled) async {
    _isOled = isOled;
    saveData(PrefName.isOled, isOled);
    if (isOled) {
      _isDarkMode = true;
      saveData(PrefName.isDarkMode, 1);
    }
    notifyListeners();
  }

  Future<void> setTheme(String theme) async {
    _theme = theme;
    _useCustomColor = false;
    _useMaterialYou = false;
    saveData(PrefName.useCustomColor, false);
    saveData(PrefName.useMaterialYou, false);
    saveData(PrefName.theme, theme);
    notifyListeners();
  }

  Future<void> setMaterialYou(bool useMaterialYou) async {
    _useMaterialYou = useMaterialYou;
    saveData(PrefName.useMaterialYou, useMaterialYou);
    if (useMaterialYou) {
      _useCustomColor = false;
      saveData(PrefName.useCustomColor, false);
    }
    notifyListeners();
  }

  Future<void> useCustomTheme(bool useCustomTheme) async {
    _useCustomColor = useCustomTheme;
    saveData(PrefName.useCustomColor, useCustomTheme);
    if (useCustomTheme) {
      _useMaterialYou = false;
      saveData(PrefName.useMaterialYou, false);
    }
    notifyListeners();
  }

  Future<void> setCustomColor(Color color) async {
    _customColor = color.value;
    saveData(PrefName.customColor, color.value);
    notifyListeners();
  }
}
