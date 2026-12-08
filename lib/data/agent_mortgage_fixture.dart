import 'dart:convert';

import '../features/generative_ui/calculator_math.dart';
import '../features/generative_ui/protocol.dart';

/// Synthetic local identity. It never authenticates a real user.
const mortgageFixtureSubject = 'local-synthetic-mortgage-review-3';
const mortgageFixtureHistoryKey =
    'youju.fixture.$mortgageFixtureSubject.history';
Map<String, dynamic> fixtureCopy(Map value) =>
    Map<String, dynamic>.from(jsonDecode(jsonEncode(value)) as Map);

class FixtureConflict implements Exception {
  FixtureConflict(this.snapshot);
  final Map<String, dynamic> snapshot;
}

/// Local repository adapter: templates are editable application data, not build assets.
class AgentMortgageFixture {
  bool get remote => false;
  void Function(Map<String, dynamic>)? onSnapshot;
  void cancel() {}
  void dispose() => cancel();
  static int _serial = 0;
  static String identity(String kind) =>
      '$kind-${DateTime.now().microsecondsSinceEpoch}-${++_serial}';
  final _snapshots = <String, Map<String, dynamic>>{};
  final _pending = <String>{};
  final _retries = <String, (String, Future<Map<String, dynamic>>)>{};
  Future<UiProtocol>? _protocol;
  Future<UiProtocol> get protocol => _protocol ??= UiProtocol.load();

  void restore(Map<String, dynamic> snapshot) {
    final id = snapshot['message']['id'] as String;
    if (!_snapshots.containsKey(id)) _snapshots[id] = fixtureCopy(snapshot);
  }

  Map<String, dynamic> snapshot(String id) => fixtureCopy(_snapshots[id]!);

  Future<Map<String, dynamic>> submit(String conversationId, String question) {
    final id = identity('assistant');
    return _run(conversationId, id, null, {
      'principal': 120000,
      'annualRate': 0,
      'years': 10,
    });
  }

  Future<Map<String, dynamic>> recalculate({
    required String messageId,
    required String clientInteractionId,
    required int expectedMessageVersion,
    required Map<String, dynamic> parameters,
  }) {
    final current = _snapshots[messageId];
    if (current == null) throw StateError('No authorized local snapshot');
    final fingerprint = jsonEncode([
      expectedMessageVersion,
      for (final name in (parameters.keys.toList()..sort()))
        [name, parameters[name]],
    ]);
    final key = '$messageId/$clientInteractionId';
    final retry = _retries[key];
    if (retry != null) {
      if (retry.$1 != fingerprint) throw FixtureConflict(snapshot(messageId));
      return retry.$2.then(fixtureCopy);
    }
    if (clientInteractionId.isEmpty ||
        _pending.contains(messageId) ||
        current['messageVersion'] != expectedMessageVersion) {
      throw FixtureConflict(snapshot(messageId));
    }
    if (parameters.length != 3 ||
        calculatorResult('mortgage_calculator', parameters) == null) {
      throw const FormatException('Invalid mortgage parameters');
    }
    _pending.add(messageId);
    final future = _run(
      current['conversationId'] as String,
      messageId,
      current,
      fixtureCopy(parameters),
    ).whenComplete(() => _pending.remove(messageId));
    _retries[key] = (fingerprint, future);
    return future.then(fixtureCopy);
  }

  Future<Map<String, dynamic>> _run(
    String conversation,
    String id,
    Map<String, dynamic>? previous,
    Map<String, dynamic> parameters,
  ) async {
    final run = identity('run');
    final parser = await protocol;
    final store = UiStreamStore(parser);
    final amountText = calculatorResult('mortgage_calculator', parameters)!;
    final amount = num.parse(amountText.replaceAll(RegExp(r'[^0-9.]'), ''));
    final loan = {
      'id': 'loan',
      'type': 'mortgage_calculator',
      'state': 'ready',
      'props': parameters,
    };
    final monthly = {
      'id': 'monthly',
      'type': 'metric_card',
      'state': 'ready',
      'props': {'label': '测试月供（CAD）', 'value': amount, 'format': 'money'},
    };
    final events = [
      {
        'seq': 1,
        'messageId': id,
        'op': 'snapshot',
        'message':
            previous?['uiMessage'] ??
            {'version': '1.0', 'id': id, 'role': 'assistant', 'components': []},
      },
      {'seq': 2, 'messageId': id, 'op': 'upsert', 'component': loan},
      {'seq': 3, 'messageId': id, 'op': 'upsert', 'component': monthly},
      {'seq': 4, 'messageId': id, 'op': 'complete'},
    ];
    // Exercise the same wire parser and run-local reducer as component streaming.
    final wire = events
        .map((e) => 'id: $run:${e['seq']}\ndata: ${jsonEncode(e)}\n\n')
        .join();
    await for (final event in decodeUiSse(Stream.value(utf8.encode(wire)))) {
      store.apply(event);
    }
    final result = <String, dynamic>{
      'clientConversationId': conversation,
      'conversationId': conversation,
      'runId': run,
      'message': {
        'id': id,
        'role': 'assistant',
        'content': '本地测试：月供估算 $amountText。',
        'createdAt':
            previous?['message']['createdAt'] ??
            DateTime.now().toUtc().toIso8601String(),
      },
      'selection': null,
      'preview': null,
      'uiMessage': store.messages[id],
      'lastSeq': store.sequence,
      'messageVersion': previous == null
          ? 2
          : (previous['messageVersion'] as int) + 1,
      'status': 'completed',
      'source': 'test-only-fixture',
      'error': null,
    };
    _snapshots[id] = fixtureCopy(result);
    return fixtureCopy(result);
  }
}
