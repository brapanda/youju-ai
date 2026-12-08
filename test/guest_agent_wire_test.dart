import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/map_viewport.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/features/agent/agent_page.dart';
import 'package:youju_ai/features/agent/guest_agent_message.dart';
import 'package:youju_ai/features/map/property_map.dart';
import 'package:youju_ai/widgets/property_cards/property_cards.dart';

class GuestHttpBinding extends LiveTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

void main() {
  final binding = GuestHttpBinding()
    ..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps;
  final url = Platform.environment['YOUJU_GUEST_TEST_URL'];
  final trial = Platform.environment['YOUJU_GUEST_TEST_TRIAL'];
  testWidgets('guest page to map over HTTP', (t) async {
    final previousPlatform = debugDefaultTargetPlatformOverride;
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      expect(
        binding.framePolicy,
        LiveTestWidgetsFlutterBindingFramePolicy.onlyPumps,
      );
      const base = String.fromEnvironment('API_BASE_URL');
      expect(base, url);
      final uri = Uri.parse(base);
      expect(uri.scheme, 'http');
      expect(['localhost', '127.0.0.1', '::1'], contains(uri.host));
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      final state = AppState(
        repository: const ApiRepository(
          ApiClient(baseUrl: base, testBackend: true),
        ),
        mock: false,
      );
      addTearDown(state.dispose);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1100, 1700);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetPhysicalSize);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AgentPage(
              state: state,
              onOpen: (_, _) {},
              onMap: (_) {},
              navigation: const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await t.pump();
      expect(state.mortgageFixtureEnabled, isFalse);
      await t.enterText(
        find.byKey(const Key('agent-input')),
        'guest-map $trial',
      );
      await t.pump();
      await t.tap(find.byIcon(Icons.arrow_upward_rounded));
      await t.pump();
      Future<void> until(bool Function() ready) async {
        final deadline = DateTime.now().add(const Duration(seconds: 20));
        while (!ready() && DateTime.now().isBefore(deadline)) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await t.pump(const Duration(milliseconds: 20));
        }
        expect(
          ready(),
          isTrue,
          reason: 'Bounded wait for genuine loopback HTTP',
        );
      }

      await until(() => find.text('guest-answer $trial').evaluate().isNotEmpty);
      final bubbleFinder = find.ancestor(
        of: find.text('guest-answer $trial'),
        matching: find.byType(GuestAgentBubble),
      );
      final bubble = t.widget<GuestAgentBubble>(bubbleFinder);
      expect(bubble.message.role, 'assistant');
      final key = bubble.key! as ValueKey<String>;
      const prefix = 'agent-guest-assistant:';
      expect(key.value, startsWith(prefix));
      final messageId = key.value.substring(prefix.length);
      expect(messageId, isNotEmpty);
      expect(bubble.message.id, messageId);
      expect(
        t
            .widgetList<PropertyTableRow>(find.byType(PropertyTableRow))
            .any(
              (card) =>
                  card.property.id == 'listing-example-001' &&
                  !card.property.locked,
            ),
        isTrue,
      );
      // Hit the real page action. Its production fallback opens the real PropertyMap.
      await t.ensureVisible(find.text('View map'));
      await t.tap(find.text('View map'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      final map = t.state<PropertyMapState>(find.byType(PropertyMap));
      // This is the same geometry-only entry point used by the native camera adapter.
      // All selection construction and HTTP work remains inside the app repositories.
      map.updateViewport(const MapViewport(43.4, -80, 44, -79, 11));
      await until(
        () => map.viewport!.items.isNotEmpty || map.viewport!.error != null,
      );
      expect(map.viewport!.error, isNull);
      expect(map.widget.query.selection, {
        'kind': 'filters',
        'filters': {
          'transaction': 'sale',
          'category': 'Condo',
          'minBedrooms': 2,
        },
      });
      expect(
        map.viewport!.items.map((item) => item.id),
        contains('listing-example-001'),
      );
      expect(
        map.viewport!.items
            .firstWhere((item) => item.id == 'listing-example-001')
            .isCluster,
        isFalse,
      );
      await state.flush();
      // Launcher witness: emitted only after both genuine UI and map responses.
      // ignore: avoid_print -- Read by the integration-test launcher.
      print('GUEST_UI_CONFIRMED $messageId');
    } finally {
      // Restore inside the test body, before binding invariant verification.
      debugDefaultTargetPlatformOverride = previousPlatform;
    }
  }, skip: url == null || url.isEmpty || trial == null || trial.isEmpty);
}
