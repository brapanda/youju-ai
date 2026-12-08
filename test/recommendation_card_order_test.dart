import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/repository.dart';
import 'package:youju_ai/ui.dart';
import 'property_detail_v11_test.dart' as fixture;

void main() {
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );
  test('Market numeric text concatenates components without addition', () {
    final raw = fixture.detail();
    final amp = Map<String, dynamic>.from(raw['ampProperty'] as Map);
    raw['ampProperty'] = amp;
    amp.addAll({
      'GarageParkingSpaces': '1',
      'ParkingSpaces': 2,
      'ParkingTotal': 3,
    });
    expect(listingParkingText(ApiRepository.decodeProperty(raw)), '3(1+2)');
    amp['GarageParkingSpaces'] = null;
    raw['garageSpaces'] = null;
    expect(listingParkingText(ApiRepository.decodeProperty(raw)), '3(2)');
    amp.addAll({
      'GarageParkingSpaces': '0',
      'ParkingSpaces': 0,
      'ParkingTotal': 0,
    });
    expect(listingParkingText(ApiRepository.decodeProperty(raw)), '0(0+0)');
    amp['BedroomsAboveGrade'] = 4;
    amp['BedroomsBelowGrade'] = 0;
    expect(propertyFacts(ApiRepository.decodeProperty(raw)).first.value, '4+0');
  });
  for (final large in [false, true]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets(
        'Homepage text below photo, more text on gradient large=$large scale=$scale',
        (t) async {
          t.view.physicalSize = const Size(390, 1200);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.resetPhysicalSize);
          addTearDown(t.view.resetDevicePixelRatio);
          final p = ApiRepository.decodeProperty(fixture.detail());
          final state = AppState(
            repository: DevelopmentRepository(),
            mock: true,
          );
          addTearDown(state.dispose);
          await t.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: SizedBox(
                      width: large ? 350 : 230,
                      child: large
                          ? LargePropertyCard(
                              property: p,
                              state: state,
                              onOpen: () {},
                            )
                          : SmallPropertyCard(
                              property: p,
                              state: state,
                              onOpen: () {},
                            ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await t.pump();
          final photoBottom = t
              .getBottomLeft(find.byType(PropertyPhoto).first)
              .dy;
          if (large) {
            expect(find.byKey(const Key('more-card-gradient')), findsOneWidget);
            expect(
              t.getBottomLeft(find.byType(ListingSource)).dy,
              lessThan(photoBottom),
            );
          } else {
            expect(
              t.getTopLeft(find.byType(ListingPrice)).dy,
              greaterThan(photoBottom),
            );
            expect(find.byKey(const Key('more-card-gradient')), findsNothing);
          }
          expect(find.byType(PropertyImageBadges), findsNothing);
          final slots = [
            find.byType(ListingPrice),
            find.byType(AdaptiveListingAddress),
            find.byType(ListingLocation),
            if (large)
              find.byType(MoreListingFacts)
            else ...[
              find.byType(PropertyFactIcons),
              find.byType(ListingMetadata),
            ],
            find.byType(ListingSource),
          ];
          for (var i = 1; i < slots.length; i++) {
            expect(
              t.getTopLeft(slots[i]).dy,
              greaterThanOrEqualTo(t.getBottomLeft(slots[i - 1]).dy - .01),
            );
          }
          expect(find.textContaining('TEST-M-001'), findsOneWidget);
          expect(find.text(r'$380,000'), findsOneWidget);
          expect(find.text('4+2'), findsOneWidget);
          expect(find.textContaining('ListingId '), findsNothing);
          expect(find.textContaining('ListingID'), findsNothing);
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
