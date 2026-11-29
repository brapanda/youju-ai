import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:youju_ai/main.dart';
import 'package:youju_ai/data/app_state.dart';
import 'package:youju_ai/data/repository.dart';

void main() {
  for (final variant in ['market-light', 'market-dark']) {
    testWidgets('capture $variant', (t) async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.withData({
            'youju.dev.theme': variant == 'market-light' ? 'light' : 'dark',
          });
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final state = AppState(mock: true, repository: DevelopmentRepository());
      await t.runAsync(() async {
        await state.repository.config();
        await (FontLoader(
          'NotoSansSC',
        )..addFont(rootBundle.load('assets/fonts/NotoSansSC.ttf'))).load();
        await (FontLoader(
          'MaterialIcons',
        )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      });
      final key = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: YoujuApp(state: state),
        ),
      );
      await t.pumpAndSettle();
      if (variant == 'agent') {
        await t.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text('Agent'),
          ),
        );
        await t.pumpAndSettle();
      } else {
        await t.runAsync(
          () => precacheImage(
            const AssetImage('assets/images/living.jpg'),
            key.currentContext!,
          ),
        );
      }
      await t.pump(const Duration(milliseconds: 500));
      await t.pumpAndSettle();
      await t.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final output = File('docs/screenshots/v2-$variant.png');
        await output.parent.create(recursive: true);
        await output.writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      await state.flush();
      expect(t.takeException(), isNull);
    });
  }
}
