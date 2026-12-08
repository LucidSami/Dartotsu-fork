import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:rhttp/rhttp.dart';

class DnsManager {
  static final Map<String, (List<String> ips, DateTime expires)> _cache = {};

  static Future<List<String>> resolveWithDoh(
    String host,
    String dnsUrl,
  ) async {
    if (InternetAddress.tryParse(host) != null) {
      return [host];
    }

    final cacheKey = '$dnsUrl|$host';
    final cached = _cache[cacheKey];
    if (cached != null && cached.$2.isAfter(DateTime.now())) {
      return cached.$1;
    }

    final query = _buildDnsQuery(host);

    final res = await Rhttp.requestBytes(
      method: HttpMethod.post,
      url: dnsUrl,
      settings: const ClientSettings(
        timeoutSettings: TimeoutSettings(
          connectTimeout: Duration(seconds: 3),
          timeout: Duration(seconds: 3),
        ),
      ),
      headers: const HttpHeaders.map({
        HttpHeaderName.contentType: 'application/dns-message',
        HttpHeaderName.accept: 'application/dns-message',
      }),
      body: HttpBody.bytes(query),
    ).timeout(const Duration(seconds: 3));

    final bytes = res.body;
    if (bytes.isEmpty) {
      throw Exception('Empty DoH response');
    }

    final answers = _parseDnsResponse(bytes);
    if (answers.isEmpty) {
      throw Exception('No A records for $host');
    }

    _cache[cacheKey] = (
      answers,
      DateTime.now().add(const Duration(seconds: 60)),
    );
    return answers;
  }

  static List<String> _parseDnsResponse(Uint8List data) {
    if (data.length < 12) return const [];
    int offset = 12; // skip header

    // Skip question
    while (offset < data.length && data[offset] != 0) {
      final len = data[offset];
      if ((len & 0xC0) == 0xC0) {
        offset += 2;
        break;
      }
      offset += len + 1;
    }
    if (offset < data.length && data[offset] == 0) {
      offset++;
    }
    offset += 4; // QTYPE + QCLASS

    final results = <String>[];

    while (offset + 10 <= data.length) {
      // name (pointer or inline)
      if ((data[offset] & 0xC0) == 0xC0) {
        offset += 2;
      } else {
        while (offset < data.length && data[offset] != 0) {
          final len = data[offset];
          if ((len & 0xC0) == 0xC0) {
            offset += 2;
            break;
          }
          offset += len + 1;
        }
        if (offset < data.length && data[offset] == 0) {
          offset++;
        }
      }

      if (offset + 10 > data.length) break;

      final type = (data[offset] << 8) | data[offset + 1];
      offset += 8; // TYPE + CLASS + TTL
      final rdLength = (data[offset] << 8) | data[offset + 1];
      offset += 2;

      if (offset + rdLength > data.length) break;

      if (type == 1 && rdLength == 4) {
        results.add(
          '${data[offset]}.${data[offset + 1]}.${data[offset + 2]}.${data[offset + 3]}',
        );
      }

      offset += rdLength;
    }

    return results;
  }

  static Uint8List _buildDnsQuery(String host) {
    // something is  happening here tooo
    final rand = Random.secure();
    final bytes = BytesBuilder();

    // Header
    bytes.add([
      rand.nextInt(256), rand.nextInt(256),
      0x01, 0x00, // standard query, recursion desired
      0x00, 0x01, // QDCOUNT = 1
      0x00, 0x00, // ANCOUNT
      0x00, 0x00, // NSCOUNT
      0x00, 0x00, // ARCOUNT
    ]);

    // Question
    for (final label in host.split('.')) {
      if (label.isEmpty) continue;
      bytes.add([label.length]);
      bytes.add(label.codeUnits);
    }
    bytes.add([0x00]); // end of name
    bytes.add([0x00, 0x01]); // QTYPE = A
    bytes.add([0x00, 0x01]); // QCLASS = IN

    return bytes.toBytes();
  }
}

enum DohProvider {
  cloudflare('https://cloudflare-dns.com/dns-query'),
  google('https://dns.google/dns-query'),
  adguard('https://dns-unfiltered.adguard.com/dns-query'),
  quad9('https://dns.quad9.net/dns-query'),
  alidns('https://dns.alidns.com/dns-query'),
  dnspod('https://doh.pub/dns-query'),
  dns360('https://doh.360.cn/dns-query'),
  quad101('https://dns.twnic.tw/dns-query'),
  mullvad('https://doh.mullvad.net/dns-query'),
  controld('https://freedns.controld.com/p0'),
  njalla('https://dns.njal.la/dns-query'),
  shecan('https://free.shecan.ir/dns-query'),
  libredns('https://doh.libredns.gr/dns-query');

  const DohProvider(this.url);
  final String url;
}
