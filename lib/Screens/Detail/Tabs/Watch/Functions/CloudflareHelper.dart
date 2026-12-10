import 'dart:async';
import 'dart:io';

import 'package:weebverse_extension_bridge/WeebVerseBridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart'
    hide CookieManager;
import 'package:flutter_inappwebview/flutter_inappwebview.dart' as webview;
import 'package:get/get.dart';

import '../../../../../NetworkManager/CookieManager.dart';
import '../../../../../NetworkManager/NetworkManager.dart';
import '../../../../../Widgets/CloudflareBypassWebView.dart';

class CloudflareHelper {
  CloudflareHelper._();

  static final RegExp _challengeUrlRegex = RegExp(
    r'CLOUDFLARE_CHALLENGE:(https?://[^\s\)\],"]+)',
    caseSensitive: false,
  );

  static final RegExp _httpStatusRegex = RegExp(
    r'\b(?:http(?:\s+error)?|status(?:\s+code)?)\s*[:=]?\s*(?:403|503)\b|'
    r'\b403\s+forbidden\b|\b503\s+service\s+unavailable\b',
    caseSensitive: false,
  );

  static bool isCloudflareError(Object? error) {
    if (error == null) return false;
    final raw = error.toString();
    if (raw.isEmpty) return false;
    final lower = raw.toLowerCase();

    if (lower.contains('cloudflare_challenge:') ||
        lower.contains('cloudflare') ||
        lower.contains('cf_clearance') ||
        lower.contains('cf-mitigated') ||
        lower.contains('just a moment') ||
        lower.contains('attention required') ||
        lower.contains('security verification')) {
      return true;
    }

    return _httpStatusRegex.hasMatch(lower);
  }

  static String? extractChallengeUrl(
    Object? error, {
    String? fallbackUrl,
    String? baseUrl,
  }) {
    if (error != null) {
      final raw = error.toString();
      final match = _challengeUrlRegex.firstMatch(raw);
      if (match != null) {
        final extracted = match.group(1)?.trim();
        if (extracted != null && extracted.isNotEmpty) {
          return normalizeUrl(extracted);
        }
      }
    }
    return resolveUrl(fallbackUrl, baseUrl: baseUrl);
  }

  static String? resolveUrl(String? rawUrl, {String? baseUrl}) {
    final normalizedBase = normalizeUrl(baseUrl);
    final trimmed = rawUrl?.trim() ?? '';
    if (trimmed.isEmpty) return normalizedBase;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return normalizeUrl(trimmed) ?? normalizedBase;
    }
    if (normalizedBase != null) {
      try {
        final resolved = Uri.parse(normalizedBase).resolve(trimmed).toString();
        return normalizeUrl(resolved) ?? normalizedBase;
      } catch (_) {}
    }
    return normalizeUrl(trimmed) ?? normalizedBase;
  }

  static String? normalizeUrl(String? rawUrl) {
    if (rawUrl == null) return null;
    var trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      if (trimmed.startsWith('/')) return null;
      trimmed = 'https://$trimmed';
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty) return null;
    return trimmed;
  }

  static List<String> _originsForUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return [url];
    final origins = <String>{url, '${uri.scheme}://${uri.host}'};
    if (uri.host.startsWith('www.')) {
      origins.add('${uri.scheme}://${uri.host.substring(4)}');
    }
    final parts = uri.host.split('.');
    if (parts.length > 2) {
      final parentHost = parts.sublist(1).join('.');
      if (parentHost.contains('.')) {
        origins.add('${uri.scheme}://$parentHost');
      }
    }
    return origins.toList();
  }

  static bool isChallengeTitle(String? title) {
    if (title == null) return true;
    final lower = title.trim().toLowerCase();
    if (lower.isEmpty) return true;
    return lower.contains('just a moment') ||
        lower.contains('attention required') ||
        lower.contains('security verification') ||
        lower.contains('verifying') ||
        lower.contains('ddos-guard') ||
        lower.contains('cloudflare');
  }

  static bool hasFreshClearanceCookie(
    Iterable<MapEntry<String, String>> cookies, {
    String? initialClearance,
  }) {
    for (final entry in cookies) {
      if (entry.key == 'cf_clearance') {
        final val = entry.value.trim();
        if (val.isNotEmpty &&
            (initialClearance == null ||
                initialClearance.isEmpty ||
                val != initialClearance)) {
          return true;
        }
      }
    }
    return false;
  }

  static bool shouldAutoCompleteVerification({
    required bool pageFinished,
    required String? title,
    required bool hasFreshClearance,
  }) {
    return pageFinished && hasFreshClearance && !isChallengeTitle(title);
  }

  static Future<void> syncWebViewSession(
    String url,
    InAppWebViewController? controller,
  ) async {
    final origins = _originsForUrl(url);
    final cookieMap = <String, String>{};
    final webCookieMgr = webview.CookieManager.instance();

    try {
      if (Platform.isAndroid || Platform.isIOS) {
        await (webCookieMgr as dynamic).flush();
      }
    } catch (_) {}

    if (Get.isRegistered<NetworkManager>()) {
      final cookieManager = Get.find<NetworkManager>().cookieManager;
      for (final origin in origins) {
        try {
          await cookieManager.readCookiesFromWebView(
            webview.WebUri(origin),
            controller,
          );
        } catch (_) {}
      }

      if (controller != null) {
        try {
          final rawDocCookie = await controller.evaluateJavascript(
            source: 'document.cookie',
          );
          if (rawDocCookie is String && rawDocCookie.trim().isNotEmpty) {
            final uri = Uri.tryParse(url);
            if (uri != null && uri.host.isNotEmpty) {
              final existingNames = cookieManager
                  .getCookiesForDomain(uri.host)
                  .map((c) => c.name)
                  .toSet();
              final parsed = <StoredCookie>[];
              for (final part in rawDocCookie.split(';')) {
                final cookie = cookieManager.parseSingleCookie(part.trim(), uri);
                if (cookie != null && !existingNames.contains(cookie.name)) {
                  parsed.add(cookie);
                  existingNames.add(cookie.name);
                }
              }
              if (parsed.isNotEmpty) {
                cookieManager.setCookies(parsed);
              }
            }
          }
        } catch (_) {}
      }

      final host = Uri.tryParse(url)?.host ?? '';
      if (host.isNotEmpty) {
        for (final c in cookieManager.getCookiesForDomain(host)) {
          cookieMap[c.name] = c.value;
        }
      }
    }

    try {
      for (final origin in origins) {
        final cookies = await webCookieMgr.getCookies(
          url: webview.WebUri(origin),
          webViewController: controller,
        );
        for (final c in cookies) {
          cookieMap[c.name] = c.value?.toString() ?? '';
        }
      }
    } catch (_) {}

    String ua = '';
    if (controller != null) {
      try {
        final evaluated = await controller.evaluateJavascript(
          source: 'navigator.userAgent',
        );
        if (evaluated is String && evaluated.trim().isNotEmpty) {
          ua = evaluated.trim();
        }
      } catch (_) {}
    }
    if (ua.isEmpty && (Platform.isAndroid || Platform.isIOS)) {
      try {
        ua = await InAppWebViewController.getDefaultUserAgent();
      } catch (_) {}
    }

    if (ua.isNotEmpty) {
      if (Get.isRegistered<NetworkManager>()) {
        Get.find<NetworkManager>().updateUserAgent(ua);
      }
      try {
        await WeebVerseRuntimeBridge.setUserAgent('', ua);
      } catch (_) {}
      for (final origin in origins) {
        try {
          await WeebVerseRuntimeBridge.setUserAgent(origin, ua);
        } catch (_) {}
      }
    }

    if (cookieMap.isNotEmpty) {
      final cookieHeader =
          cookieMap.entries.map((e) => '${e.key}=${e.value}').join('; ');
      for (final origin in origins) {
        try {
          final host = Uri.tryParse(origin)?.host ?? '';
          if (host.isNotEmpty) {
            WeebVerseRuntimeBridge.cookiesMap[host] = cookieHeader;
          }
          if (!Platform.isAndroid) {
            await WeebVerseRuntimeBridge.setCookies(origin, cookieHeader);
          }
        } catch (_) {}
      }
    }
  }

  static Future<bool> openBypass(
    BuildContext context, {
    required String url,
    String? title,
  }) async {
    final normalized = normalizeUrl(url);
    if (normalized == null || !context.mounted) return false;
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CloudflareBypassWebView(
          url: normalized,
          title: title,
        ),
      ),
    );
    return result == true;
  }
}
