import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'api_contract.g.dart';
import 'models.dart';

class ApiFailure implements Exception {
  const ApiFailure(this.status, this.code, this.message, {this.requestId});
  final int status;
  final String code, message;
  final String? requestId;
  @override
  String toString() => '$code${status == 0 ? '' : ' · HTTP $status'}\n$message';
}

class ApiClient {
  const ApiClient({
    this.baseUrl = const String.fromEnvironment('API_BASE_URL'),
    this.testBackend = const bool.fromEnvironment('TEST_BACKEND'),
    this.transport,
  });
  final String baseUrl;
  final bool testBackend;
  final http.Client? transport;

  Future<Map<String, dynamic>> call(
    String operation, {
    Map<String, String> path = const {},
    Map<String, String> query = const {},
    Map<String, dynamic>? body,
  }) async {
    if (baseUrl.isEmpty) throw const ContractUnavailable();
    final base = Uri.tryParse(baseUrl);
    if (base == null ||
        !base.hasAuthority ||
        base.userInfo.isNotEmpty ||
        base.query.isNotEmpty ||
        base.fragment.isNotEmpty ||
        base.path.replaceAll('/', '').isNotEmpty ||
        (base.scheme != 'https' &&
            !(base.scheme == 'http' && testBackend && !kReleaseMode))) {
      throw const ApiFailure(
        0,
        'INVALID_BASE_URL',
        '需配置 HTTPS API 根地址；HTTP 只允许显式开启的 debug 测试后端。',
      );
    }
    if (testBackend && kReleaseMode) {
      throw const ApiFailure(0, 'TEST_BACKEND_FORBIDDEN', '测试后端不能用于 release。');
    }
    final op = (apiContract['operations'] as Map)[operation] as Map?;
    if (op == null) {
      throw StateError('Operation absent from contract: $operation');
    }
    var endpoint = op['path'] as String;
    path.forEach(
      (key, value) =>
          endpoint = endpoint.replaceAll('{$key}', Uri.encodeComponent(value)),
    );
    if (endpoint.contains('{')) throw ArgumentError('Missing path parameter');
    final uri = base.replace(
      path: endpoint,
      queryParameters: query.isEmpty ? null : query,
    );
    final client = transport ?? http.Client();
    try {
      final request = http.Request(op['method'] as String, uri);
      request.headers['Accept'] = 'application/json';
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(
            Duration(seconds: operation == 'sendAgentMessage' ? 60 : 12),
          );
      dynamic decoded;
      try {
        decoded = jsonDecode(utf8.decode(response.bodyBytes));
      } catch (_) {
        throw ApiFailure(
          response.statusCode,
          'INVALID_RESPONSE',
          '服务未返回契约 JSON。',
        );
      }
      if (decoded is! Map<String, dynamic>) {
        throw ApiFailure(
          response.statusCode,
          'INVALID_RESPONSE',
          '响应必须为 JSON 对象。',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final error = decoded['error'] as Map?;
        throw ApiFailure(
          response.statusCode,
          error?['code'] as String? ?? 'HTTP_ERROR',
          error?['message'] as String? ?? '请求失败。',
          requestId: error?['requestId'] as String?,
        );
      }
      return decoded;
    } on TimeoutException {
      if (operation == 'sendAgentMessage') {
        throw const ApiFailure(0, 'TIMEOUT', '等待 Agent 回复超时，可手动重试。');
      }
      throw const ApiFailure(0, 'TIMEOUT', '连接超时，请检查测试服务器、局域网与端口。');
    } on http.ClientException {
      throw const ApiFailure(
        0,
        'NETWORK_ERROR',
        '无法访问后端；网页请同时检查 CORS 和混合内容限制。',
      );
    } finally {
      if (transport == null) client.close();
    }
  }

  Future<List<Map<String, dynamic>>> pages(
    String operation, {
    Map<String, dynamic>? body,
    Map<String, String> path = const {},
  }) async {
    final result = <Map<String, dynamic>>[];
    final seen = <String>{};
    String? cursor;
    do {
      final data = await call(
        operation,
        path: path,
        query: body == null ? {'limit': '100', 'cursor': ?cursor} : const {},
        body: body == null
            ? null
            : {
                ...body,
                'page': {'limit': 100, 'cursor': ?cursor},
              },
      );
      result.addAll((data['items'] as List).cast<Map<String, dynamic>>());
      final page = data['page'] as Map;
      if (page['hasMore'] == false) break;
      cursor = page['nextCursor'] as String?;
      if (cursor == null || cursor.isEmpty || !seen.add(cursor)) {
        throw const ApiFailure(0, 'INVALID_PAGINATION', '分页游标缺失或重复，已停止请求。');
      }
    } while (true);
    return result;
  }
}
