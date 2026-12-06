// R8–R11 (docs/specs/ui_visual_rules.md § 2): the HUD budget. The real
// host `WorldScreen` of a loopback room of 8 players, in town and in a
// dungeon, at 16:9 and 16:10: the map rect keeps ≥ 75 % of the window,
// no band crosses it, every band stays within its cap and the 8 party
// rows fit in the side band with the chat still there.
import 'package:echos_del_tiempo/app/app.dart';
import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:echos_del_tiempo/core/settings/game_settings.dart';
import 'package:echos_del_tiempo/core/settings/settings_providers.dart';
import 'package:echos_del_tiempo/features/combat/presentation/game_sprites.dart';
import 'package:echos_del_tiempo/features/combat/presentation/sprite_catalog.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_controller.dart';
import 'package:echos_del_tiempo/features/world/presentation/world_screen.dart';
import 'package:echos_del_tiempo/game_engine/models/profile_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../features/world/big_room_fixture.dart';
import '../real_fonts.dart';

const _windows = {'16:9': Size(1280, 720), '16:10': Size(1280, 800)};

Future<SessionController> _world(WidgetTester tester, Size window,
    {required bool town}) async {
  tester.view.physicalSize = window;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late List<SessionController> all;
  late GameSprites sprites;
  await tester.runAsync(() async {
    sprites = await GameSprites.load(await SpriteCatalog.load());
    (all, _) = await bigRoom(8, town: town);
  });
  addTearDown(() {
    for (final c in all.reversed) {
      if (c.mounted) c.dispose();
    }
  });
  final host = all.first;
  await tester.pumpWidget(EcosApp(
    overrides: [
      sessionEngineProvider.overrideWithValue(host.engine),
      profileStoreProvider.overrideWithValue(InMemoryProfileStore()),
      sessionClockProvider
          .overrideWithValue(const SessionClock(autoStart: false)),
      sessionControllerProvider.overrideWith((ref) => host),
      gameSpritesProvider.overrideWith((ref) => sprites),
      gameSettingsProvider.overrideWith((ref) => GameSettingsController(
          store: InMemoryGameSettingsStore(), initial: const GameSettings())),
    ],
    home: const WorldScreen(),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return host;
}

Rect _rect(WidgetTester tester, String key) =>
    tester.getRect(find.byKey(ValueKey(key)));

bool _inside(Rect outer, Rect r) =>
    outer.inflate(0.5).contains(r.topLeft) &&
    outer.inflate(0.5).contains(r.bottomRight);

void main() {
  setUpAll(loadRealFonts);

  for (final MapEntry(key: ratio, value: window) in _windows.entries) {
    for (final town in [true, false]) {
      final where = town ? 'pueblo' : 'mazmorra';
      testWidgets('presupuesto del HUD: 8 jugadores, $ratio, $where',
          (tester) async {
        final c = await _world(tester, window, town: town);
        expect(c.view!.session.playerList.length, 8);
        final map = _rect(tester, 'world-map-rect');
        final area = window.width * window.height;
        // R8: the map keeps ≥ 75 % of the window.
        expect(map.width * map.height / area, greaterThanOrEqualTo(0.75),
            reason: 'R8 $map');
        // R10: each band within its cap.
        final top = _rect(tester, 'world-frame-top');
        final side = _rect(tester, 'world-frame-side');
        final bottom = _rect(tester, 'world-frame-bottom');
        expect(top.height, lessThanOrEqualTo(window.height * 0.04 + 0.01),
            reason: 'R10 top');
        expect(bottom.height, lessThanOrEqualTo(window.height * 0.08 + 0.01),
            reason: 'R10 bottom');
        expect(side.width, lessThanOrEqualTo(window.width * 0.12 + 0.01),
            reason: 'R10 side');
        // R9: no band crosses the map; over it only the overlay (notices
        // and tooltips), exactly on the map rect.
        for (final b in [top, side, bottom]) {
          final i = b.intersect(map);
          expect(i.width <= 0.01 || i.height <= 0.01, isTrue,
              reason: 'R9 $b × $map');
        }
        expect(_rect(tester, 'world-frame-overlay'), map);
        // R11: the 8 rows of the group, whole, inside the side band (no
        // scroll), and the chat still in its band.
        final rows = find.byType(PartyRow);
        expect(rows, findsNWidgets(8));
        for (var i = 0; i < 8; i++) {
          final r = tester.getRect(rows.at(i));
          expect(_inside(side, r), isTrue, reason: 'R11 $r');
        }
        expect(
            find.descendant(
                of: find.byKey(const ValueKey('world-frame-side')),
                matching: find.byType(Scrollable)),
            findsNothing);
        final chat = find.byKey(const ValueKey('world-slot-world.chat'));
        expect(chat, findsOneWidget);
        final cr = tester.getRect(chat);
        expect(_inside(bottom, cr), isTrue, reason: 'R11 chat $cr');
        expect(cr.width, greaterThan(100));
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 30));
      });
    }
  }
}
