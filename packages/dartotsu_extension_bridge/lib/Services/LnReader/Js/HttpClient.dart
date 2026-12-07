import 'dart:convert';
import 'dart:io';

import 'package:flutter_qjs/flutter_qjs.dart';
import 'package:http/http.dart' as http;
import 'package:http_interceptor/http_interceptor.dart';

import '../../../NetworkClient.dart';

class JsHttpClient {
  late JavascriptRuntime runtime;
  JsHttpClient(this.runtime);

  // Reused for every request this instance makes, rather than calling
  // MClient.init() fresh per call - when the host app hasn't supplied its
  // own http.Client, MClient.init() falls back to a brand new
  // IOClient(HttpClient()) (its own socket pool) each time, and nothing
  // here was ever closing the previous one.
  InterceptedClient? _client;

  void init() {
    InterceptedClient client() => _client ??= MClient.init();

    runtime.onMessage('http_head', (dynamic args) async {
      return await _toHttpResponse(client(), "HEAD", args);
    });
    runtime.onMessage('http_get', (dynamic args) async {
      return await _toHttpResponse(client(), "GET", args);
    });
    runtime.onMessage('http_post', (dynamic args) async {
      return await _toHttpResponse(client(), "POST", args);
    });
    runtime.onMessage('http_put', (dynamic args) async {
      return await _toHttpResponse(client(), "PUT", args);
    });
    runtime.onMessage('http_delete', (dynamic args) async {
      return await _toHttpResponse(client(), "DELETE", args);
    });
    runtime.onMessage('http_patch', (dynamic args) async {
      return await _toHttpResponse(client(), "PATCH", args);
    });
    runtime.evaluate('''
class Response {
  constructor(url, result) {
    this.url = url;
    this.response = JSON.parse(result);
  }
  get status() {
    return this.response.statusCode;
  }
  get statusText() {
    return this.response.reasonPhrase;
  }
  get ok() {
    return this.status >= 200 && this.status <= 299;
  }
  get redirected() {
    return this.response.isRedirect;
  }
  get headers() {
    const h = this.response.headers || {};
    if (!h.get) {
      h.get = function(key) {
        if (!key) return null;
        const lk = key.toLowerCase();
        for (const k of Object.keys(h)) {
          if (k.toLowerCase() === lk) return h[k];
        }
        return null;
      };
    }
    return h;
  }
  get body() {
    return this.response.body;
  }
  json() {
    const val = JSON.parse(this.body);
    return new Promise(function(resolve, reject) {
      resolve(val);
    });
  }
  text() {
    const val = this.body;
    return new Promise(function(resolve, reject) {
      resolve(val);
    });
  }
}

async function fetchApi(url, init) {
  const method = init?.method ? init.method.toLowerCase() : "get";
  const result = await sendMessage(
    "http_" + method,
    JSON.stringify([url, init?.headers, init?.body])
  );
  return new Response(url, result);
}

// @libs/fetch also exports fetchText: a `.text()` shortcut that never throws.
async function fetchText(url, init, _encoding) {
  try {
    const res = await fetchApi(url, init);
    return await res.text();
  } catch (e) {
    return "";
  }
}

// fetchProto (protobuf responses) is not supported by this runtime.
async function fetchProto() {
  throw new Error("fetchProto is not supported");
}

globalThis.fetch = fetchApi;
var fetch = fetchApi;
''');
  }
}

Future<String> _toHttpResponse(Client client, String method, List args) async {
  final url = args[0] as String;
  final headers = (args[1] as Map?)?.toMapStringString ?? <String, String>{};
  if (!headers.keys.any((k) => k.toLowerCase() == 'user-agent')) {
    headers['User-Agent'] =
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  }
  if (!headers.keys.any((k) => k.toLowerCase() == 'accept')) {
    headers['Accept'] =
        'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8';
  }
  if (!headers.keys.any((k) => k.toLowerCase() == 'accept-language')) {
    headers['Accept-Language'] = 'en-US,en;q=0.9';
  }
  final body = args.length >= 3
      ? args[2] is List
            ? args[2] as List
            : args[2] is String
            ? args[2] as String
            : (args[2] as Map?)?.toMapStringDynamic
      : null;
  var request = http.Request(method, Uri.parse(url));
  request.headers.addAll(headers);
  if ((request.headers[HttpHeaders.contentTypeHeader]?.contains(
        "application/json",
      )) ??
      false) {
    request.body = body is String ? body : json.encode(body);
    request.headers.addAll(headers);
    http.StreamedResponse response = await client.send(request);
    final res = Response(
      "",
      response.statusCode,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
    Map<String, dynamic> resMap = res.toJson();
    final bodyBytes = await response.stream.toBytes();
    resMap["body"] = utf8.decode(bodyBytes, allowMalformed: true);
    resMap["url"] = response.request?.url.toString() ?? url;
    return jsonEncode(resMap);
  }
  String? formData;
  if (body is Map && body.containsKey("_data")) {
    final dataList = body["_data"];
    if (dataList is List) {
      formData = dataList
          .map(
            (e) =>
                "${Uri.encodeQueryComponent((e is List ? e[0] : '').toString())}"
                "=${Uri.encodeQueryComponent((e is List && e.length > 1 ? e[1] : '').toString())}",
          )
          .join("&");
      headers["content-type"] =
          "application/x-www-form-urlencoded; charset=UTF-8";
    }
  } else if (body is Map && body.containsKey("params")) {
    final params = body["params"];
    if (params is Map) {
      formData = params.entries
          .map(
            (e) =>
                "${Uri.encodeQueryComponent(e.key.toString())}"
                "=${Uri.encodeQueryComponent(e.value.toString())}",
          )
          .join("&");
      headers["content-type"] =
          "application/x-www-form-urlencoded; charset=UTF-8";
    }
  }
  final future = switch (method) {
    "HEAD" => client.head(Uri.parse(url), headers: headers),
    "GET" => client.get(Uri.parse(url), headers: headers),
    "POST" => client.post(
      Uri.parse(url),
      headers: headers,
      body: formData ?? body,
    ),
    "PUT" => client.put(
      Uri.parse(url),
      headers: headers,
      body: formData ?? body,
    ),
    "DELETE" => client.delete(
      Uri.parse(url),
      headers: headers,
      body: formData ?? body,
    ),
    _ => client.patch(Uri.parse(url), headers: headers, body: formData ?? body),
  };
  return jsonEncode((await future).toJson());
}

extension ResponseExtexsion on Response {
  Map<String, dynamic> toJson() => {
    'body': body,
    'headers': headers,
    'isRedirect': isRedirect,
    'persistentConnection': persistentConnection,
    'reasonPhrase': reasonPhrase,
    'statusCode': statusCode,
    'request': {
      'contentLength': request?.contentLength,
      'finalized': request?.finalized,
      'followRedirects': request?.followRedirects,
      'headers': request?.headers,
      'maxRedirects': request?.maxRedirects,
      'method': request?.method,
      'persistentConnection': request?.persistentConnection,
      'url': request?.url.toString(),
    },
  };
}

extension ToMapExtension on Map? {
  Map<String, dynamic>? get toMapStringDynamic {
    return this?.map((key, value) => MapEntry(key.toString(), value));
  }

  Map<String, String>? get toMapStringString {
    return this?.map(
      (key, value) => MapEntry(key.toString(), value.toString()),
    );
  }
}
