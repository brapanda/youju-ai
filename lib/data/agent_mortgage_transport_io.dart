import 'dart:convert';
import 'dart:io';

import 'agent_mortgage_transport.dart';

MortgageWire createWire() => _LoopbackWire();

class _LoopbackWire implements MortgageWire {
  final String _origin = Platform.environment['YOUJU_TUNNEL_URL'] ?? '';
  final String? _bearer = Platform.environment['YOUJU_TUNNEL_BEARER'];
  HttpClient? _client;
  bool _disposed = false;
  @override
  Future<MortgageWireResponse> request(
    String method,
    String path,
    String accept, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    if (!Platform.isWindows || _disposed) {
      throw const MortgageTransportError('unavailable');
    }
    final origin = validateMortgageLoopback(_origin);
    final bearer = _bearer;
    if (bearer == null || bearer.isEmpty || bearer.contains(RegExp(r'\s'))) {
      throw const MortgageTransportError(
        'unavailable: runtime authorization missing',
      );
    }
    final client = _client ??= HttpClient();
    client.findProxy = (_) => 'DIRECT';
    client.connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client
          .openUrl(method, origin.replace(path: path, queryParameters: query))
          .timeout(const Duration(seconds: 15));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $bearer');
      request.headers.set(HttpHeaders.acceptHeader, accept);
      if (body != null) {
        request.headers.set(HttpHeaders.contentTypeHeader, mortgageMedia);
        request.add(utf8.encode(jsonEncode(body)));
      }
      final response = await request.close().timeout(
        const Duration(seconds: 45),
      );
      return MortgageWireResponse(
        response.statusCode,
        response.headers.value(HttpHeaders.contentTypeHeader) ?? '',
        response,
      );
    } catch (_) {
      throw const MortgageTransportError('unavailable');
    }
  }

  @override
  void cancel() {
    _client?.close(force: true);
    _client = null;
  }

  @override
  void dispose() {
    _disposed = true;
    cancel();
  }
}
