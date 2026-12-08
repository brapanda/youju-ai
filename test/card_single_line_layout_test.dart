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
  for (final large in [false, true]) {
    for (final width in [220.0, 320.0, 600.0]) {
      for (final scale in [1.0, 1.8]) {
        testWidgets(
          'Single line long fields / half overlay large=$large width=$width scale=$scale',
          (t) async {
            t.view.physicalSize = const Size(800, 1500);
            t.view.devicePixelRatio = 1;
            addTearDown(t.view.resetPhysicalSize);
            addTearDown(t.view.resetDevicePixelRatio);
            final raw = fixture.detail();
            raw['address'] =
                'PRIMARY BEDROOM 2123 Very Long Bur Oak Avenue Apartment North Entrance';
            raw['ampProperty'] = {
              ...raw['ampProperty'] as Map,
              'ListOfficeName':
                  'EXTRA LONG REAL ESTATE BROKERAGE COMPANY INCORPORATED LIMITED',
              'CityRegion': 'Cornell Long Community Name',
              'GarageParkingSpaces': '2',
              'ParkingSpaces': 3,
              'ParkingTotal': 5,
            };
            final p = ApiRepository.decodeProperty(raw),
                state = AppState(
                  repository: DevelopmentRepository(),
                  mock: true,
                );
            addTearDown(state.dispose);
            await t.pumpWidget(
              MaterialApp(
                theme: ThemeData(
                  brightness: scale == 1 ? Brightness.light : Brightness.dark,
                ),
                home: MediaQuery(
                  data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                  child: Scaffold(
                    body: SingleChildScrollView(
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: SizedBox(
                          width: width,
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
              ),
            );
            await t.pump();
            expect(t.takeException(), isNull);
            final caption = find.byKey(const Key('listing-date-caption'));
            final captionText = find.descendant(
              of: caption,
              matching: find.byType(Text),
            );
            expect(
              t.getRect(captionText).right,
              closeTo(t.getRect(find.byType(ListingPrice)).right, .5),
            );
            expect(
              t.widget<Text>(captionText).style!.fontSize,
              greaterThan(11),
            );
            expect(
              t
                  .getRect(captionText)
                  .overlaps(t.getRect(find.byType(FavoriteButton))),
              isFalse,
            );
            final card = t.getRect(find.byType(GlassPanel).first);
            for (final text
                in find
                    .descendant(
                      of: find.byType(GlassPanel).first,
                      matching: find.byType(Text),
                    )
                    .evaluate()) {
              final widget = text.widget as Text;
              expect(widget.maxLines, 1, reason: widget.data);
              expect(widget.softWrap, false, reason: widget.data);
              final bounds = t.getRect(find.byWidget(widget));
              expect(
                bounds.left,
                greaterThanOrEqualTo(card.left - .5),
                reason: widget.data,
              );
              expect(
                bounds.right,
                lessThanOrEqualTo(card.right + .5),
                reason: widget.data,
              );
            }
            if (large) {
              final locationText = find.descendant(
                of: find.byKey(const Key('more-location-line')),
                matching: find.byType(Text),
              );
              expect(
                t.widget<Text>(locationText).data,
                'Markham · L6B 0R1 · Cornell Long Community Name',
              );
              expect(t.widget<Text>(locationText).maxLines, 1);
              final frame = t.getRect(find.byKey(const Key('more-card-frame'))),
                  gradient = t.getRect(
                    find.byKey(const Key('more-card-gradient')),
                  );
              expect(frame.width / frame.height, closeTo(4 / 3, .01));
              expect(
                gradient.height,
                lessThanOrEqualTo(frame.height * .5 + .01),
              );
              expect(gradient.top, closeTo(frame.top + frame.height * .5, .01));
              expect(
                t.getTopLeft(find.byKey(const Key('more-card-overlay'))).dy,
                greaterThanOrEqualTo(gradient.top),
              );
              expect(
                find.textContaining('Cornell Long Community Name'),
                findsOneWidget,
              );
              final combined = t.getRect(
                find.byKey(const Key('more-status-facts-row')),
              );
              final stats = t.getRect(find.byType(PropertyFactIcons));
              expect(stats.right, closeTo(combined.right, .5));
            } else {
              expect(
                find.textContaining('Cornell Long Community Name'),
                findsNothing,
              );
              expect(find.textContaining('Markham'), findsOneWidget);
            }
          },
        );
      }
    }
  }
  for (final status in ['Active', 'Sold']) {
    for (final width in [320.0, 600.0]) {
      testWidgets(
        'Compact row long date right aligned with favorite gap $status $width',
        (t) async {
          t.view.physicalSize = const Size(800, 1200);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.resetPhysicalSize);
          addTearDown(t.view.resetDevicePixelRatio);
          final raw = fixture.detail(status: status);
          raw['ampProperty'] = {
            ...raw['ampProperty'] as Map,
            'ListingContractDate': '2026-01-01',
            'CloseDate': '2026-11-30',
          };
          final p = ApiRepository.decodeProperty(raw),
              state = AppState(repository: DevelopmentRepository(), mock: true);
          addTearDown(state.dispose);
          await t.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: SizedBox(
                      width: width,
                      child: PropertyTableRow(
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
          final captionText = find.descendant(
            of: find.byKey(const Key('listing-date-caption')),
            matching: find.byType(Text),
          );
          final text = t.widget<Text>(captionText);
          expect(text.maxLines, 1);
          expect(text.softWrap, false);
          expect(text.style!.fontSize, 14);
          final rect = t.getRect(captionText),
              favorite = t.getRect(find.byType(FavoriteButton));
          expect(
            rect.right,
            closeTo(t.getRect(find.byType(ListingPrice)).right, .5),
          );
          expect(favorite.left - rect.right, greaterThanOrEqualTo(7.5));
          expect(rect.overlaps(favorite), isFalse);
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
