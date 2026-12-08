import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart'
    hide CookieManager;
import 'package:flutter_inappwebview/flutter_inappwebview.dart' as webview;
import 'package:get/get.dart';

import '../Functions/Function.dart';
import '../NetworkManager/NetworkManager.dart';
import '../Screens/Detail/Tabs/Watch/Functions/CloudflareHelper.dart';

class CloudflareBypassWebView extends StatefulWidget {
  final String url;
  final String? title;

  const CloudflareBypassWebView({
    super.key,
    required this.url,
    this.title,
  });

  @override
  State<CloudflareBypassWebView> createState() =>
      _CloudflareBypassWebViewState();
}

class _CloudflareBypassWebViewState extends State<CloudflareBypassWebView> {
  InAppWebViewController? _controller;
  Timer? _checkTimer;
  double _progress = 0.0;
  bool _prepared = false;
  bool _initialLoadComplete = false;
  bool _challengeSeen = false;
  bool _resolved = false;
  bool _syncing = false;
  String? _initialClearance;
  String? _cleanUserAgent;
  String _statusText = 'Complete the security verification below...';
  late String _currentUrl;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.url;
    _prepareSession();
    _checkTimer = Timer.periodic(
      const Duration(milliseconds: 1200),
      (_) => _probeResolution(),
    );
  }

  Future<void> _prepareSession() async {
    try {
      final uri = Uri.tryParse(widget.url);
      if (uri != null && uri.host.isNotEmpty) {
        final origins = <String>{
          '${uri.scheme}://${uri.host}',
          if (uri.host.startsWith('www.'))
            '${uri.scheme}://${uri.host.substring(4)}',
        };
        final parts = uri.host.split('.');
        if (parts.length > 2) {
          final parent = parts.sublist(1).join('.');
          if (parent.contains('.')) {
            origins.add('${uri.scheme}://$parent');
          }
        }
        final webCookieMgr = webview.CookieManager.instance();
        for (final origin in origins) {
          try {
            final cookies = await webCookieMgr.getCookies(
              url: webview.WebUri(origin),
            );
            for (final c in cookies) {
              if (c.name == 'cf_clearance' &&
                  (_initialClearance == null || _initialClearance!.isEmpty)) {
                _initialClearance = c.value?.toString();
              }
            }
          } catch (_) {}
          try {
            await webCookieMgr.deleteCookie(
              url: webview.WebUri(origin),
              name: 'cf_clearance',
            );
          } catch (_) {}
        }
        if (Get.isRegistered<NetworkManager>()) {
          Get.find<NetworkManager>().cookieManager.deleteCookie(
            uri.host,
            'cf_clearance',
          );
        }
      }
      if (Platform.isAndroid || Platform.isIOS) {
        try {
          var ua = await InAppWebViewController.getDefaultUserAgent();
          if (Platform.isAndroid) {
            ua = ua
                .replaceAll('; wv)', ')')
                .replaceAll(RegExp(r' Version/[\d.]+ '), ' ');
          }
          if (ua.trim().isNotEmpty) {
            _cleanUserAgent = ua.trim();
          }
        } catch (_) {}
      }
    } catch (_) {}
    if (mounted) {
      setState(() => _prepared = true);
    }
  }

  @override
  void dispose() {
    _checkTimer?.cancel();
    super.dispose();
  }

  Future<void> _probeResolution({bool forceConfirm = false}) async {
    if (!mounted || _resolved || _syncing) return;
    final controller = _controller;
    if (controller == null && !forceConfirm) return;

    try {
      final current = (await controller?.getUrl())?.toString() ?? _currentUrl;
      _currentUrl = current;

      var isChallengeDom = false;
      var hasReadyBody = false;

      if (controller != null) {
        final rawTitle = (await controller.getTitle())?.toLowerCase() ?? '';
        final domState = await controller.evaluateJavascript(
          source: '''
            (function() {
              try {
                var t = (document.title || '').toLowerCase();
                var text = (document.body && document.body.innerText ? document.body.innerText : '').toLowerCase();
                var hasChallenge = !!(
                  document.querySelector('#challenge-running, #cf-challenge-running, #challenge-stage, #challenge-form, .challenge-form, #challenge-platform, #turnstile-wrapper, iframe[src*="challenges.cloudflare.com"], iframe[src*="turnstile"], iframe[src*="cloudflare"]') ||
                  t.indexOf('just a moment') !== -1 ||
                  t.indexOf('attention required') !== -1 ||
                  t.indexOf('security verification') !== -1 ||
                  text.indexOf('checking your browser') !== -1 ||
                  text.indexOf('verify you are human') !== -1
                );
                var len = (document.body && document.body.innerHTML) ? document.body.innerHTML.length : 0;
                return JSON.stringify({ challenge: hasChallenge, len: len });
              } catch (e) {
                return JSON.stringify({ challenge: false, len: 0 });
              }
            })();
          ''',
        );
        isChallengeDom = rawTitle.contains('just a moment') ||
            rawTitle.contains('attention required') ||
            rawTitle.contains('security verification') ||
            (domState is String && domState.contains('"challenge":true'));
        if (domState is String && !domState.contains('"len":0')) {
          hasReadyBody = true;
        }
        if (isChallengeDom) {
          _challengeSeen = true;
        }
      }

      var hasFreshClearance = false;
      try {
        final cookies = await webview.CookieManager.instance().getCookies(
          url: webview.WebUri(current),
          webViewController: controller,
        );
        for (final c in cookies) {
          if (c.name == 'cf_clearance') {
            final val = c.value?.toString() ?? '';
            if (val.isNotEmpty &&
                (_initialClearance == null || val != _initialClearance)) {
              hasFreshClearance = true;
            }
            break;
          }
        }
      } catch (_) {}

      final challengeCleared = _challengeSeen && !isChallengeDom && hasReadyBody;
      final autoVerified = _initialLoadComplete &&
          !isChallengeDom &&
          (hasFreshClearance || challengeCleared);

      if (forceConfirm || autoVerified) {
        await _completeBypass(current);
      } else if (mounted && isChallengeDom) {
        setState(() {
          _statusText =
              'Solve the Cloudflare check above or wait a moment for auto-verification.';
        });
      }
    } catch (_) {}
  }

  Future<void> _completeBypass(String url) async {
    if (_resolved || _syncing) return;
    _syncing = true;
    if (mounted) {
      setState(() {
        _statusText = 'Verification detected! Syncing session...';
      });
    }

    try {
      await CloudflareHelper.syncWebViewSession(url, _controller);
      _resolved = true;
      _checkTimer?.cancel();
      snackString('Cloudflare verification synced');
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      }
    } finally {
      _syncing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).colorScheme;
    final hostLabel = Uri.tryParse(_currentUrl)?.host ?? '';
    final appBarTitle = widget.title?.isNotEmpty == true
        ? widget.title!
        : (hostLabel.isNotEmpty ? hostLabel : 'Cloudflare Verification');

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              appBarTitle,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              'Cloudflare Bypass',
              style: TextStyle(fontSize: 12, color: theme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Reload',
            onPressed: () => _controller?.reload(),
            icon: const Icon(Icons.refresh_rounded),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.tonalIcon(
              onPressed: _syncing
                  ? null
                  : () => _probeResolution(forceConfirm: true),
              icon: _syncing
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.verified_user_rounded, size: 18),
              label: const Text('Sync & Retry'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: theme.surfaceContainerHigh,
            child: Row(
              children: [
                Icon(
                  Icons.shield_outlined,
                  size: 18,
                  color: theme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _statusText,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: theme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_progress > 0 && _progress < 1)
            LinearProgressIndicator(value: _progress, minHeight: 2.5),
          Expanded(
            child: !_prepared
                ? const Center(child: CircularProgressIndicator())
                : InAppWebView(
                    initialUrlRequest: URLRequest(
                      url: webview.WebUri(widget.url),
                    ),
                    initialSettings: InAppWebViewSettings(
                      javaScriptEnabled: true,
                      domStorageEnabled: true,
                      thirdPartyCookiesEnabled: true,
                      cacheEnabled: true,
                      mediaPlaybackRequiresUserGesture: false,
                      useShouldOverrideUrlLoading: true,
                      userAgent: Platform.isAndroid
                          ? _cleanUserAgent
                          : 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
                              'AppleWebKit/537.36 (KHTML, like Gecko) '
                              'Chrome/124.0.0.0 Safari/537.36',
                    ),
                    onWebViewCreated: (controller) {
                      _controller = controller;
                    },
                    onProgressChanged: (_, progress) {
                      if (mounted) {
                        setState(() => _progress = progress / 100.0);
                      }
                    },
                    onLoadStop: (_, url) async {
                      if (url != null) {
                        _currentUrl = url.toString();
                      }
                      _initialLoadComplete = true;
                      await _probeResolution();
                    },
                    shouldOverrideUrlLoading: (_, _) async {
                      return NavigationActionPolicy.ALLOW;
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
