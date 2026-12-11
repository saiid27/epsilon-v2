import 'dart:async';

import 'package:http/http.dart' as http;

/// Retries reads (GET/HEAD) that fail before any answer arrives, such as
/// Safari's "Load failed" when a connection drops. Writes are sent once, so
/// nothing is ever inserted twice.
class RetryingHttpClient extends http.BaseClient {
  RetryingHttpClient([http.Client? inner]) : _inner = inner ?? http.Client();

  final http.Client _inner;
  static const _delays = [
    Duration(milliseconds: 500),
    Duration(milliseconds: 1200),
    Duration(milliseconds: 2500),
  ];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final method = request.method.toUpperCase();
    if (request is! http.Request || (method != 'GET' && method != 'HEAD')) {
      return _inner.send(request);
    }
    for (var attempt = 0; ; attempt++) {
      final copy = http.Request(request.method, request.url)
        ..headers.addAll(request.headers)
        ..followRedirects = request.followRedirects
        ..maxRedirects = request.maxRedirects
        ..persistentConnection = request.persistentConnection;
      try {
        return await _inner.send(copy);
      } on http.ClientException {
        if (attempt >= _delays.length) rethrow;
        await Future<void>.delayed(_delays[attempt]);
      }
    }
  }

  @override
  void close() => _inner.close();
}
