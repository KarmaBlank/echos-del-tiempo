import 'dart:io';
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:echos_del_tiempo/app/theme/retro_theme.dart';
import 'package:echos_del_tiempo/core/settings/game_settings.dart';
import 'package:echos_del_tiempo/core/settings/settings_providers.dart';
import 'package:echos_del_tiempo/features/world/presentation/hud/tool_hud.dart';
import 'package:echos_del_tiempo/features/world/presentation/hud/world_hud.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_controller.dart';
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/models/profile_store.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../game_engine/session_test_helpers.dart';
import '../../real_fonts.dart';

/// The tool prompt keeps its size whatever the party row takes
/// (mining_smithing.md § 1.7), and E says on screen what is missing.
/// `PROMPT_PREVIEW=<folder>` saves the images.
void main() {
  for (final screen in const [Size(1280, 720), Size(1920, 1080)]) {
    for (final size in TextSize.values) {
      for (var others = 0; others < 4; others++) {
        for (final chat in ChatVisibility.values) {
        testWidgets('${screen.width.toInt()} ${size.name} +$others ${chat.name}',
            (tester) async {
          tester.view.physicalSize = screen;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await loadRealFonts(tester);
          final engine = sessionEngine(zones: true);
          final c = SessionController(
            engine: engine,
            store: InMemoryProfileStore(
                newProfile('Ana', 'guerrero').copyWith(level: 40, credits: 150)),
            clock: const SessionClock(autoStart: false),
          );
          await c.start();
          addTearDown(c.dispose);
          expect(c.travelPlace(kBosque), isTrue);
          expect(c.travelMine(0), isTrue);
          final (sx, sy) = c.mineLevel!.station;
          c.teleport((sx + 0.5) * 16, (sy + 1.5) * 16);
          c.view!.session.away = [
            for (var i = 0; i < others; i++)
              AwayPlayer('a$i', 'Jugador $i', 'Bosque', kBosque),
          ];
          expect(c.mineStationSpot, isNotNull);
          final redraw = ValueNotifier(0);
          addTearDown(redraw.dispose);
          final focus = FocusNode();
          addTearDown(focus.dispose);
          await tester.pumpWidget(ProviderScope(
            overrides: [
              profileStoreProvider.overrideWithValue(InMemoryProfileStore()),
              sessionClockProvider
                  .overrideWithValue(const SessionClock(autoStart: false)),
              sessionEngineProvider.overrideWithValue(engine),
              gameSettingsProvider.overrideWith((ref) => GameSettingsController(
                  store: InMemoryGameSettingsStore(),
                  initial: GameSettings(textSize: size, chat: chat))),
            ],
            child: MaterialApp(
              theme: RetroTheme.build(),
              builder: (context, child) => 
                  RetroTextScale(factor: size.factor, child: child!),
              home: Scaffold(
                body: ListenableBuilder(
                  listenable: redraw,
                  builder: (_, child) => WorldHud(
                      view: c.view!, controller: c, chatFocus: focus),
                ),
              ),
            ),
          ));
          await tester.pump();
          final card = find.descendant(
              of: find.byType(ToolPrompt), matching: find.byType(DsCard));
          final prompt = tester.getRect(card);
          final party =
              tester.getRect(find.byKey(const ValueKey('hud-party-boxes')));
          final chatRect = tester.getRect(find.byKey(ValueKey(
              chat == ChatVisibility.hidden ? 'world-slot-world.chat' : 'chat-input')));
          // Centered on the map, not the window (ui_reform.md § 7).
          final map = tester.getRect(
              find.byKey(const ValueKey('world-frame-overlay')));
          void clear(Rect r) {
            expect(r.center.dx, closeTo(map.center.dx, 2));
            expect(r.overlaps(party), isFalse);
            expect(r.overlaps(chatRect), isFalse);
            expect((Offset.zero & screen).contains(r.topLeft), isTrue);
          }

          expect(prompt.width, closeTo(tester.getSize(card).width, 1),
              reason: 'never shrunk');
          clear(prompt);

          expect(c.mineUse(), isFalse);
          redraw.value++;
          await tester.pump();
          final notice = find.byKey(const ValueKey('hud-action-notice'));
          expect(tester.widget<DsToast>(notice).message,
              'Para la estación te falta: ₵50 · Lingote de cobre ×4');
          clear(tester.getRect(notice));
          for (final p in tester.renderObjectList<RenderParagraph>(
              find.descendant(of: notice, matching: find.byType(RichText)))) {
            expect(p.didExceedMaxLines, isFalse);
          }
          if (Platform.environment['PROMPT_PREVIEW'] case final out?) {
            await tester.runAsync(() async {
              final layer =
                  tester.binding.renderViews.first.debugLayer! as OffsetLayer;
              final img = await layer.toImage(Offset.zero & screen);
              final png = await img.toByteData(format: ui.ImageByteFormat.png);
              File('$out/${screen.width.toInt()}_${size.name}_${others}_'
                      '${chat.name}.png')
                  .writeAsBytesSync(png!.buffer.asUint8List());
            });
          }
          await tester.pump(const Duration(seconds: 5));
          await tester.pump();
          expect(notice, findsNothing);
          expect(tester.takeException(), isNull);
        });
        }
      }
    }
  }
}
