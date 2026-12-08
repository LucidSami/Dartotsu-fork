import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:rhttp/rhttp.dart';

import '../Functions/Function.dart';
import '../Widgets/CloudflareBypassWebView.dart';

class LogInterceptor extends Interceptor {
  static DateTime? _lastCfSnackAt;
  @override
  Future<InterceptorResult<HttpRequest>> beforeRequest(
    HttpRequest request,
  ) async {
    request.additionalData['startTime'] = DateTime.now();
    debugPrint('→ ${request.method.value} ${request.url}');
    return Interceptor.next(request);
  }

  @override
  Future<InterceptorResult<HttpResponse>> afterResponse(
    HttpResponse response,
  ) async {
    final start = response.request.additionalData['startTime'];
    final ms = start is DateTime
        ? DateTime.now().difference(start).inMilliseconds
        : null;
    final remaining = response.headerMap['x-ratelimit-remaining'];
    final parts = <String>[
      '← ${response.statusCode}',
      response.request.url.toString(),
    ];

    if (ms != null) {
      parts.add('(${ms}ms)');
    }

    if (remaining != null) {
      parts.add('Remaining: $remaining');
    }

    debugPrint(parts.join(' '));

    final cloudflare =
        [403, 503].contains(response.statusCode) &&
        [
          "cloudflare-nginx",
          "cloudflare",
        ].contains(response.headerMap['server']?.toLowerCase());

    if (cloudflare) {
      final now = DateTime.now();
      if (_lastCfSnackAt == null ||
          now.difference(_lastCfSnackAt!) > const Duration(seconds: 5)) {
        _lastCfSnackAt = now;
        final ctx = Get.context;
        snackString(
          '⚠️ Detected Cloudflare protection',
          child: ctx == null
              ? null
              : IconButton(
                  onPressed: () => navigateToPage(
                    ctx,
                    CloudflareBypassWebView(url: response.request.url),
                  ),
                  icon: const Icon(Icons.open_in_new_rounded, size: 24),
                ),
        );
      }
    }

    return Interceptor.next();
  }

  @override
  Future<InterceptorResult<RhttpException>> onError(
    RhttpException exception,
  ) async {
    final req = exception.request;
    final start = req.additionalData['startTime'];
    final ms = start is DateTime
        ? DateTime.now().difference(start).inMilliseconds
        : null;

    debugPrint(
      '× ${req.method.value} ${req.url}'
      '${ms != null ? ' (${ms}ms)' : ''}\n'
      '  $exception',
    );

    return Interceptor.next();
  }
}
