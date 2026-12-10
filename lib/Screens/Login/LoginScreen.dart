import 'package:weebverse/Widgets/LoadSvg.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../Services/ServiceSwitcher.dart';
import '../../Theme/LanguageSwitcher.dart';
import '../Home/Widgets/ServiceSwitcherBar.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  LoginScreenState createState() => LoginScreenState();
}

class LoginScreenState extends State<LoginScreen> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).colorScheme;
    var service = Provider.of<MediaServiceProvider>(context).currentService;
    var screen = service.loginScreen;
    if (screen == null) {
      return service.notImplemented(widget.runtimeType.toString());
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 64),
                Text(
                  getString.appName,
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.w100,
                    fontSize: 64,
                    color: theme.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  getString.appTagline,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14),
                ),
                const SizedBox(height: 38),
                _buildLoginButton(context),
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ServiceSwitcherBar(title: getString.home.toUpperCase()),
          ),
        ],
      ),
    );
  }

  Widget _buildLoginButton(BuildContext context) {
    final theme = Theme.of(context).colorScheme;
    var service = Provider.of<MediaServiceProvider>(context).currentService;
    return ElevatedButton.icon(
      onPressed: () => service.data.login(context),
      icon: Padding(
        padding: const EdgeInsets.only(right: 24.0),
        child: loadSvg(
          service.iconPath,
          width: 18,
          height: 18,
          color: theme.onPrimaryContainer,
        ),
      ),
      label: Text(
        getString.login,
        style: TextStyle(
          fontFamily: 'Poppins',
          color: theme.onPrimaryContainer,
          fontWeight: FontWeight.bold,
        ),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: theme.primaryContainer,
        padding: const EdgeInsets.only(
          top: 26,
          bottom: 26,
          left: 24,
          right: 42,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
