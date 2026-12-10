import 'dart:async';
import 'dart:io';

import 'package:weebverse_extension_bridge/WeebVerseBridge.dart';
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
  Timer? _settleTimer;
  double _progress = 0.0;
  bool _prepared = false;
  bool _isLoading = true;
  bool _resolved = false;
  bool _syncing = false;
  String? _initialClearance;
  String _statusText = 'Complete the security check above, then tap "Sync & Retry" once the site loads.';
  late String _currentUrl;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.url;
    _prepareSession();
  }

  Set<String> _originsForUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return {url};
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
    return origins;
  }

  Future<void> _prepareSession() async {
    try {
      final origins = _originsForUrl(widget.url);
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
      }
    } catch (_) {}
    if (mounted) {
      setState(() => _prepared = true);
    }
  }

  @override
  void dispose() {
    _settleTimer?.cancel();
    super.dispose();
  }

  Future<void> _clearCookiesAndReload() async {
    _settleTimer?.cancel();
    try {
      final targetUrl = _currentUrl;
      final origins = _originsForUrl(targetUrl);
      final webCookieMgr = webview.CookieManager.instance();
      for (final origin in origins) {
        try {
          await webCookieMgr.deleteCookies(url: webview.WebUri(origin));
        } catch (_) {}
        try {
          final host = Uri.tryParse(origin)?.host ?? '';
          if (host.isNotEmpty) {
            WeebVerseRuntimeBridge.cookiesMap.remove(host);
          }
        } catch (_) {}
      }
      final uri = Uri.tryParse(targetUrl);
      if (uri != null && uri.host.isNotEmpty && Get.isRegistered<NetworkManager>()) {
        await Get.find<NetworkManager>().cookieManager.deleteCookiesForDomain(uri.host);
      }
      _initialClearance = null;
      if (mounted) {
        setState(() {
          _statusText = 'Site cookies cleared. Complete the verification check above.';
        });
      }
      await _controller?.reload();
    } catch (_) {}
  }

  Future<void> _evaluatePageState(String loadedUrl) async {
    if (!mounted || _resolved || _syncing) return;
    final controller = _controller;
    if (controller == null) return;

    try {
      final title = await controller.getTitle();
      if (!mounted || _resolved || _syncing || _isLoading) return;

      final webCookieMgr = webview.CookieManager.instance();
      final cookieEntries = <MapEntry<String, String>>[];
      final targets = <String>{loadedUrl, ..._originsForUrl(loadedUrl)};
      for (final target in targets) {
        try {
          final cookies = await webCookieMgr.getCookies(
            url: webview.WebUri(target),
            webViewController: controller,
          );
          for (final c in cookies) {
            cookieEntries.add(MapEntry(c.name, c.value?.toString() ?? ''));
          }
        } catch (_) {}
      }

      if (CloudflareHelper.isChallengeTitle(title)) {
        _settleTimer?.cancel();
        if (mounted) {
          setState(() {
            _statusText =
                'Complete the security check above. Tap "Sync & Retry" once the site loads.';
          });
        }
        return;
      }

      final hasFreshClearance = CloudflareHelper.hasFreshClearanceCookie(
        cookieEntries,
        initialClearance: _initialClearance,
      );

      if (CloudflareHelper.shouldAutoCompleteVerification(
        pageFinished: !_isLoading,
        title: title,
        hasFreshClearance: hasFreshClearance,
      )) {
        _settleTimer?.cancel();
        if (mounted) {
          setState(() {
            _statusText = 'Verification detected! Finalizing session...';
          });
        }
        _settleTimer = Timer(const Duration(milliseconds: 1200), () {
          if (!mounted || _resolved || _syncing || _isLoading) return;
          _completeBypass(_currentUrl);
        });
      }
    } catch (_) {}
  }

  Future<void> _completeBypass(String url) async {
    if (_resolved || _syncing) return;
    _settleTimer?.cancel();
    _syncing = true;
    if (mounted) {
      setState(() {
        _statusText = 'Syncing verification session...';
      });
    }

    try {
      await CloudflareHelper.syncWebViewSession(url, _controller);
      _resolved = true;
      snackString('Cloudflare verification synced');
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      }
    } finally {
      if (mounted) {
        setState(() {
          _syncing = false;
        });
      } else {
        _syncing = false;
      }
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
            tooltip: 'Clear site cookies & reload',
            onPressed: _syncing ? null : _clearCookiesAndReload,
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
          IconButton(
            tooltip: 'Reload',
            onPressed: _syncing ? null : () => _controller?.reload(),
            icon: const Icon(Icons.refresh_rounded),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.tonalIcon(
              onPressed: _syncing
                  ? null
                  : () => _completeBypass(_currentUrl),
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
                      databaseEnabled: true,
                      thirdPartyCookiesEnabled: true,
                      cacheEnabled: true,
                      mediaPlaybackRequiresUserGesture: false,
                      supportMultipleWindows: false,
                      useShouldOverrideUrlLoading: false,
                      userAgent: (Platform.isAndroid || Platform.isIOS)
                          ? null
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
                    onLoadStart: (_, url) {
                      _settleTimer?.cancel();
                      _isLoading = true;
                      if (url != null) {
                        _currentUrl = url.toString();
                      }
                    },
                    onLoadStop: (_, url) async {
                      _isLoading = false;
                      if (url != null) {
                        _currentUrl = url.toString();
                      }
                      await _evaluatePageState(_currentUrl);
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
