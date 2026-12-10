import 'package:weebverse/Functions/Extensions.dart';
import 'package:weebverse/Services/ServiceSwitcher.dart';
import 'package:weebverse/Widgets/LoadSvg.dart';
import 'package:flutter/material.dart';

import '../../../Widgets/CustomBottomDialog.dart';
import '../../Settings/SettingsBottomSheet.dart';
import 'AvtarWidget.dart';

class LoadingWidget extends StatelessWidget {
  const LoadingWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.currentService();
    final theme = Theme.of(context).colorScheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 34.0,
          top: 36.statusBar(),
          child: GestureDetector(
            onTap: () => serviceSwitcher(context),
            child: loadSvg(
              service.iconPath,
              width: 38.0,
              height: 38.0,
              color: theme.onSurface,
            ),
          ),
        ),
        Container(
          padding: EdgeInsets.only(
            left: 86.0,
            right: 92.0,
            top: 53.statusBar(),
          ),
          width: double.infinity,
          child: const LinearProgressIndicator(),
        ),
        Positioned(
          right: 32,
          top: 36.statusBar(),
          child: GestureDetector(
            child: const SettingIconWidget(icon: Icons.settings),
            onTap: () => showCustomBottomDialog(
              context,
              const SettingsBottomSheet(),
            ),
          ),
        ),
      ],
    );
  }
}
