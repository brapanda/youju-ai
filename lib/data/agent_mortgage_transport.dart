import 'dart:async';
import 'dart:convert';

import 'agent_mortgage_fixture.dart';
import 'agent_mortgage_transport_stub.dart'
    if (dart.library.io) 'agent_mortgage_transport_io.dart'
    as platform;
import '../features/generative_ui/protocol.dart';

const mortgageMedia = 'application/vnd.youju.agent-ui.v1+json';

class MortgageTransportError implements Exception {
  const MortgageTransportError(this.reason, [this.status]);
  final String reason;
  final int? status;
  @override
  String toString() =>
      'Mortgage transport: $reason${status == null ? '' : ' ($status)'}';
}

Uri validateMortgageLoopback(String value) {
  final uri = Uri.tryParse(value);
  if (!RegExp(r'^http://127\.0\.0\.1:[0-9]+/?$').hasMatch(value) ||
      uri == null ||
      uri.scheme != 'http' ||
      uri.host != '127.0.0.1' ||
      !uri.hasPort ||
      uri.port < 1 ||
      uri.port > 65535 ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.path.isNotEmpty && uri.path != '/')) {
    throw const MortgageTransportError(
      'unavailable: invalid loopback configuration',
    );
  }
  return uri;
}

class MortgageWireResponse {
  MortgageWireResponse(this.status, this.media, this.bytes);
  final int status;
  final String media;
  final Stream<List<int>> bytes;
}

abstract class MortgageWire {
  Future<MortgageWireResponse> request(
    String method,
    String path,
    String accept, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  });
  void cancel();
  void dispose();
}

/// Each instance owns a single runtime identity and never persists remote data.
class AgentMortgageTransport extends AgentMortgageFixture {
  AgentMortgageTransport({MortgageWire? wire})
    : wire = wire ?? platform.createWire();
  final MortgageWire wire;
  final _confirmed = <String, Map<String, dynamic>>{};
  int _epoch = 0;
  bool _disposed = false;
  @override
  bool get remote => true;
  @override
  void restore(Map<String, dynamic> snapshot) {} // Never authorize from local data.
  @override
  void cancel() {
    _epoch++;
    wire.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    cancel();
    wire.dispose();
    _confirmed.clear();
  }

  void _active(int epoch) {
    if (_disposed || epoch != _epoch) {
      throw const MortgageTransportError('operation superseded');
    }
  }

  Future<MortgageWireResponse> _request(
    String method,
    String path,
    String media, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    MortgageWireResponse response;
    try {
      response = await wire.request(
        method,
        path,
        media,
        query: query,
        body: body,
      );
    } on MortgageTransportError {
      rethrow;
    } catch (_) {
      throw const MortgageTransportError('unavailable');
    }
    if (response.status < 200 || response.status >= 300) {
      await response.bytes.take(0).drain<void>();
      throw MortgageTransportError('request rejected', response.status);
    }
    if (response.media.split(';').first.trim().toLowerCase() != media) {
      await response.bytes.take(0).drain<void>();
      throw const MortgageTransportError('unexpected response media');
    }
    return response;
  }

  Future<Map<String, dynamic>> _json(
    String method,
    String path, {
    String media = mortgageMedia,
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final response = await _request(
      method,
      path,
      media,
      query: query,
      body: body,
    );
    try {
      return Map<String, dynamic>.from(
        jsonDecode(
          await utf8.decoder
              .bind(response.bytes.timeout(const Duration(seconds: 45)))
              .join(),
        ) as Map,
      );
    } catch (_) {
      throw const MortgageTransportError('invalid or incomplete response');
    }
  }

  Future<void> _validate(
    Map<String, dynamic> snapshot, {
    String? run,
    String? message,
  }) async {
    final parser = await protocol;
    final m = snapshot['message'];
    final ui = snapshot['uiMessage'];
    if (m is! Map ||
        m['id'] is! String ||
        (m['id'] as String).isEmpty ||
        m['content'] is! String ||
        ui is! Map<String, dynamic> ||
        ui['id'] != m['id'] ||
        snapshot['runId'] is! String ||
        (snapshot['runId'] as String).isEmpty ||
        snapshot['conversationId'] is! String ||
        (snapshot['conversationId'] as String).isEmpty ||
        (run != null && snapshot['runId'] != run) ||
        (message != null && m['id'] != message) ||
        snapshot['lastSeq'] is! int ||
        (snapshot['lastSeq'] as int) < 1 ||
        snapshot['messageVersion'] is! int ||
        (snapshot['messageVersion'] as int) < 1 ||
        ![
          'running',
          'completed',
          'failed',
          'cancelled',
        ].contains(snapshot['status'])) {
      throw const MortgageTransportError('invalid authorized snapshot');
    }
    final components = parser.components(ui);
    if (components.map((c) => c['id']).toSet().length != components.length ||
        components.any(
          (c) =>
              parser.variants.containsKey(c['type']) &&
              !parser.validComponent(c),
        )) {
      throw const MortgageTransportError('invalid authorized components');
    }
  }

  void _publish(Map<String, dynamic> value, int epoch) {
    _active(epoch);
    _confirmed[value['message']['id'] as String] = fixtureCopy(value);
    onSnapshot?.call(fixtureCopy(value));
  }

  Future<Map<String, dynamic>> _snapshot(
    String run,
    String message,
    int epoch,
  ) async {
    final value = await _json(
      'GET',
      '/v1/agent/runs/${Uri.encodeComponent(run)}',
    );
    _active(epoch);
    await _validate(value, run: run, message: message);
    _active(epoch);
    return value;
  }

  Future<Map<String, dynamic>> _consume(
    Map<String, dynamic> accepted,
    int epoch,
  ) async {
    await _validate(accepted);
    _active(epoch);
    final run = accepted['runId'] as String;
    final message = accepted['message']['id'] as String;
    var current = accepted;
    _publish(current, epoch);
    final store = UiStreamStore(await protocol);
    while (true) {
      _active(epoch);
      if (current['status'] != 'running') return fixtureCopy(current);
      store.install(
        current['uiMessage'] as Map<String, dynamic>,
        current['lastSeq'] as int,
      );
      try {
        final response = await _request(
          'GET',
          '/v1/agent/runs/${Uri.encodeComponent(run)}/events',
          'text/event-stream',
          query: {'afterSeq': '${store.sequence}'},
        );
        _active(epoch);
        await for (final event in decodeUiSse(
          response.bytes.timeout(const Duration(seconds: 45)),
          runId: run,
        )) {
          _active(epoch);
          if (event['messageId'] != message) {
            throw const FormatException('Wrong message');
          }
          if ((event['seq'] as int) <= store.sequence) continue;
          store.apply(event);
          // Reducer consumes partial state; only authorized snapshots confirm values.
          if (store.completed) break;
        }
      } on MortgageTransportError catch (e) {
        if (e.status != 410 && e.reason != 'unavailable') rethrow;
      } on FormatException {
        // Gap, invalid wire ID or incomplete stream: resync without resubmission.
      } on TimeoutException {
        // Silence disconnects the subscription, never the server run.
      } catch (_) {
        _active(epoch);
      }
      final recovered = await _snapshot(run, message, epoch);
      if ((recovered['lastSeq'] as int) < store.sequence ||
          (recovered['messageVersion'] as int) <
              (current['messageVersion'] as int) ||
          recovered['conversationId'] != current['conversationId']) {
        throw const MortgageTransportError('stale authorized snapshot');
      }
      current = recovered;
      _publish(current, epoch);
      if (current['status'] == 'running') {
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    }
  }

  @override
  Future<Map<String, dynamic>> submit(
    String conversationId,
    String question,
  ) async {
    cancel();
    final epoch = _epoch;
    final body = {
      'clientConversationId': conversationId,
      'clientMessageId': AgentMortgageFixture.identity('request'),
      'message': question,
      'fixtureScenarioId': 'mortgage-zero',
    };
    final accepted = await _post('/v1/agent/messages', body, epoch);
    _active(epoch);
    return _consume(accepted, epoch);
  }

  // A transport retry reuses the exact body, including the idempotency key.
  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
    int epoch,
  ) async {
    try {
      return await _json('POST', path, body: body);
    } on MortgageTransportError catch (e) {
      _active(epoch);
      if (e.reason != 'unavailable' &&
          e.reason != 'invalid or incomplete response') {
        rethrow;
      }
      return _json('POST', path, body: body);
    }
  }

  @override
  Future<Map<String, dynamic>> recalculate({
    required String messageId,
    required String clientInteractionId,
    required int expectedMessageVersion,
    required Map<String, dynamic> parameters,
  }) async {
    final current = _confirmed[messageId];
    if (current == null) {
      throw const MortgageTransportError('authorized snapshot required');
    }
    cancel();
    final epoch = _epoch;
    final components = (current['uiMessage']['components'] as List).cast<Map>();
    final loan = components.singleWhere(
      (c) => c['type'] == 'mortgage_calculator',
    );
    try {
      final accepted = await _post(
        '/v1/agent/messages/${Uri.encodeComponent(messageId)}/interactions',
        {
          'clientInteractionId': clientInteractionId,
          'componentId': loan['id'],
          'expectedMessageVersion': expectedMessageVersion,
          'operation': 'recalculateMortgage',
          'parameters': fixtureCopy(parameters),
        },
        epoch,
      );
      _active(epoch);
      await _validate(accepted, message: messageId);
      if (accepted['runId'] == current['runId'] ||
          accepted['conversationId'] != current['conversationId'] ||
          (accepted['messageVersion'] as int) <
              (current['messageVersion'] as int)) {
        throw const MortgageTransportError('stale interaction acceptance');
      }
      return await _consume(accepted, epoch);
    } on MortgageTransportError catch (e) {
      if (e.status != 409) rethrow;
      final latest = await messages(current['conversationId'] as String);
      _active(epoch);
      final snapshot = latest.singleWhere(
        (s) => s['message']?['id'] == messageId,
      );
      _publish(snapshot, epoch);
      throw FixtureConflict(snapshot);
    }
  }

  Future<List<Map<String, dynamic>>> _pages(String path, String media) async {
    final items = <Map<String, dynamic>>[];
    final seen = <String>{};
    String? cursor;
    do {
      final page = await _json(
        'GET',
        path,
        media: media,
        query: {'limit': '100', 'cursor': ?cursor},
      );
      items.addAll(
        (page['items'] as List).map((v) => Map<String, dynamic>.from(v as Map)),
      );
      if (page['page']['hasMore'] != true) break;
      cursor = page['page']['nextCursor'] as String?;
      if (cursor == null || !seen.add(cursor)) {
        throw const MortgageTransportError('invalid history cursor');
      }
    } while (true);
    if (_disposed) throw const MortgageTransportError('session closed');
    return items;
  }

  Future<List<Map<String, dynamic>>> conversations() =>
      _pages('/v1/me/conversations', 'application/json');
  Future<List<Map<String, dynamic>>> messages(String conversation) async {
    final epoch = _epoch;
    final items = await _pages(
      '/v1/me/conversations/${Uri.encodeComponent(conversation)}/messages',
      mortgageMedia,
    );
    _active(epoch);
    for (final item in items.where((i) => i.containsKey('uiMessage'))) {
      await _validate(item);
      _active(epoch);
      if (item['conversationId'] != conversation) {
        throw const MortgageTransportError('wrong history conversation');
      }
      _confirmed[item['message']['id'] as String] = fixtureCopy(item);
    }
    return items;
  }
}
