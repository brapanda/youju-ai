import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:json_schema/json_schema.dart';

/// Shared contract is loaded locally; no remote refs or executable payloads.
class UiProtocol {
  UiProtocol(Map<String, dynamic> schema)
    : schema = JsonSchema.create(schema),
      eventSchema = JsonSchema.create({
        '\$ref': '#/definitions/event',
        'definitions': schema['definitions'],
      }),
      variants = {
        for (final v in schema['definitions']['component']['oneOf'] as List)
          v['properties']['type']['const'] as String: JsonSchema.create(v),
      };
  final JsonSchema schema;
  final JsonSchema eventSchema;
  final Map<String, JsonSchema> variants;
  static Future<UiProtocol> load() async {
    final bytes = await rootBundle.load('contracts/generative-ui.schema.json');
    return UiProtocol(
      jsonDecode(
        utf8.decode(
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        ),
      ) as Map<String, dynamic>,
    );
  }

  bool validComponent(Map<String, dynamic> c) =>
      variants[c['type']]?.validate(c).isValid ?? false;
  List<Map<String, dynamic>> components(Map<String, dynamic> message) {
    if (message['version'] != '1.0' ||
        message['role'] != 'assistant' ||
        message['components'] is! List ||
        (message['components'] as List).length > 100) {
      throw const FormatException('Invalid UI message');
    }
    return (message['components'] as List)
        .map((v) => Map<String, dynamic>.from(v as Map))
        .toList();
  }
}

/// Payload-only SSE adapter. A confirmed backend operation must supply bytes.
/// Event IDs are monotonic, retries are idempotent; gaps require snapshot replay.
class UiStreamStore {
  UiStreamStore(this.protocol);
  final UiProtocol protocol;
  final Map<String, Map<String, dynamic>> messages = {};
  int sequence = 0;
  bool completed = false;
  void install(Map<String, dynamic> message, int watermark) {
    protocol.components(message);
    messages
      ..clear()
      ..[message['id'] as String] =
          jsonDecode(jsonEncode(message)) as Map<String, dynamic>;
    sequence = watermark;
    completed = false;
  }

  void apply(Map<String, dynamic> e) {
    if (!protocol.eventSchema.validate(e).isValid) {
      throw const FormatException('Invalid event envelope');
    }
    final seq = e['seq'];
    if (seq is! int || seq <= 0) {
      throw const FormatException('Invalid sequence');
    }
    if (seq <= sequence) return;
    if (completed) throw const FormatException('Run already complete');
    if (seq != sequence + 1) {
      throw const FormatException('Stream gap: reload snapshot');
    }
    final id = e['messageId'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('Invalid message ID');
    }
    final op = e['op'];
    if (op == 'snapshot') {
      final m = Map<String, dynamic>.from(e['message'] as Map);
      final components = protocol.components(m);
      if (m['id'] != id ||
          components.map((c) => c['id']).toSet().length != components.length) {
        throw const FormatException('Invalid snapshot');
      }
      messages[id] = jsonDecode(jsonEncode(m)) as Map<String, dynamic>;
    } else {
      final message = messages[id];
      if (message == null) throw const FormatException('Snapshot required');
      final list = List<Map<String, dynamic>>.from(
        (message['components'] as List).map(
          (v) => Map<String, dynamic>.from(v as Map),
        ),
      );
      if (op == 'upsert') {
        final c = Map<String, dynamic>.from(e['component'] as Map);
        if (protocol.variants.containsKey(c['type']) &&
            !protocol.validComponent(c)) {
          throw const FormatException('Invalid component');
        }
        final index = list.indexWhere((v) => v['id'] == c['id']);
        if (index >= 0) {
          list[index] = c;
        } else {
          final after = e['afterId'];
          final at = after == null
              ? list.length
              : list.indexWhere((v) => v['id'] == after) + 1;
          if (after != null && at == 0) {
            throw const FormatException('Unknown insertion anchor');
          }
          list.insert(at, c);
        }
      } else if (op == 'remove') {
        list.removeWhere((v) => v['id'] == e['componentId']);
      } else if (op != 'complete') {
        throw const FormatException('Unknown operation');
      }
      if (list.length > 100) throw const FormatException('Component limit');
      messages[id] = {...message, 'components': list};
    }
    sequence = seq;
    completed = op == 'complete';
  }
}

Stream<Map<String, dynamic>> decodeUiSse(
  Stream<List<int>> bytes, {
  String? runId,
}) async* {
  var data = <String>[];
  String? wireId;
  var count = 0;
  await for (final line
      in bytes.transform(utf8.decoder).transform(const LineSplitter())) {
    count += line.length;
    if (count > 1000000) throw const FormatException('SSE event too large');
    if (line.isEmpty) {
      if (data.isNotEmpty) {
        final event = Map<String, dynamic>.from(
          jsonDecode(data.join('\n')) as Map,
        );
        if (runId != null &&
            (event['seq'] is! int ||
                (event['seq'] as int) < 1 ||
                wireId != '$runId:${event['seq']}')) {
          throw const FormatException('Invalid SSE run or sequence');
        }
        yield event;
      }
      data = [];
      wireId = null;
      count = 0;
    } else if (line.startsWith('data:')) {
      data.add(line.substring(5).trimLeft());
    } else if (line.startsWith('id:')) {
      wireId = line.substring(3).trimLeft();
    }
  }
  // An unterminated event is discarded; it can be replayed after reconnect.
}
