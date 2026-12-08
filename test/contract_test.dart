import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('proposed OpenAPI parses and all local refs resolve', () {
    final document =
        loadYaml(File('contracts/openapi.yaml').readAsStringSync()) as YamlMap;
    expect(document['openapi'], '3.1.0');
    expect(
      document['x-approval-status'],
      'proposed-awaiting-user-confirmation',
    );
    final operations = <String>{};
    void visit(Object? node) {
      if (node is Map) {
        if (node.containsKey(r'$ref')) {
          final reference = node[r'$ref'] as String;
          expect(reference, startsWith('#/'));
          Object? target = document;
          for (final segment in reference.substring(2).split('/')) {
            expect(target, isA<Map>());
            target = (target as Map)[segment];
            expect(target, isNotNull, reason: reference);
          }
        }
        if (node.containsKey('operationId')) {
          expect(operations.add(node['operationId'] as String), isTrue);
        }
        node.values.forEach(visit);
      } else if (node is List) {
        node.forEach(visit);
      }
    }

    visit(document);
    expect(
      operations,
      containsAll([
        'searchListings',
        'getListing',
        'getAppConfig',
        'getListingMap',
      ]),
    );
    final locked = document['components']['schemas']['LockedListing'] as Map;
    expect(locked['additionalProperties'], isFalse);
    expect(
      (locked['properties'] as Map).keys,
      unorderedEquals(['id', 'access']),
    );
  });
}
