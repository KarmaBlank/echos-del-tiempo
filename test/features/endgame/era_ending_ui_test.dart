// The end of the era screens (docs/specs/ending.md § 6). Goldens:
//   flutter test --update-goldens test/features/endgame/era_ending_ui_test.dart
@Tags(['golden'])
library;

import 'package:echos_del_tiempo/app/theme/retro_theme.dart';
import 'package:echos_del_tiempo/features/combat/presentation/game_sprites.dart';
import 'package:echos_del_tiempo/features/combat/presentation/sprite_catalog.dart';
import 'package:echos_del_tiempo/features/endgame/presentation/era_ending_screens.dart';
import 'package:echos_del_tiempo/game_engine/models/era_ending.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../real_fonts.dart';

const _ending = EraEnding(day: 164, heroes: [
  EraHero(
      id: 'p0',
      name: 'Lucia',
      classId: 'maga',
      level: 50,
      highlight: EraHighlight.damage,
      value: 41230),
  EraHero(
      id: 'p1',
      name: 'Tomas',
      classId: 'guerrero',
      level: 50,
      highlight: EraHighlight.finalBlow),
  EraHero(
      id: 'p2',
      name: 'Martin',
      classId: 'paladin',
      level: 50,
      highlight: EraHighlight.healing,
      value: 18900),
  EraHero(id: 'p3', name: 'Sol', classId: 'tirador', level: 49),
]);

Future<GameSprites?> _sprites(WidgetTester tester) => tester.runAsync(() async {
      final cat = await SpriteCatalog.load();
      await cat.loadProcedural();
      return GameSprites.load(cat);
    });

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await loadRealFonts(tester);
  await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: RetroTheme.build(),
          home: Scaffold(
              backgroundColor: const Color(0xFF1C3A1C), body: child))));
  await tester.pump();
}

void main() {
  testWidgets('HÉROES DE LA ERA: cards, highlights, summary, buttons',
      (tester) async {
    final sprites = await _sprites(tester);
    var credits = 0, close = 0;
    await _pump(
        tester,
        EraHeroesScreen(
            ending: _ending,
            sprites: sprites,
            onCredits: () => credits++,
            onClose: () => close++));
    expect(find.text('EL DEVORADOR DE ERAS CAYO'), findsOneWidget);
    expect(find.text('HEROES DE LA ERA'), findsOneWidget);
    expect(find.text('Más daño: 41230'), findsOneWidget);
    expect(find.text('Golpe final'), findsOneWidget);
    expect(find.text('Más curación: 18900'), findsOneWidget);
    // A hero without a highlight shows no line.
    expect(find.textContaining('Sol'.toUpperCase()), findsOneWidget);
    expect(find.text('Días jugados: 164 · Jefes vencidos: 10/10'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile('goldens/era_heroes.png'));
    await tester.tap(find.byKey(const ValueKey('era-credits')));
    await tester.tap(find.byKey(const ValueKey('era-to-town')));
    expect((credits, close), (1, 1));
    expect(find.text('VOLVER AL PUEBLO'), findsOneWidget);
  });

  testWidgets('replay: the second button only closes', (tester) async {
    await _pump(
        tester,
        EraHeroesScreen(
            ending: _ending, replay: true, onCredits: () {}, onClose: () {}));
    expect(find.text('CERRAR'), findsOneWidget);
  });

  testWidgets('credits: roll, SALTEAR and end on their own', (tester) async {
    var done = 0;
    await _pump(
        tester,
        EraCredits(
            onDone: () => done++, duration: const Duration(seconds: 2)));
    expect(find.text('Gracias por jugar'), findsOneWidget);
    expect(find.text('KarmaBlank'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('era-skip')));
    expect(done, 1);
    await tester.pump(const Duration(seconds: 3));
    expect(done, 2);
  });

  testWidgets('credits golden (still, reduced motion)', (tester) async {
    await _pump(tester, EraCredits(onDone: () {}, reduceMotion: true));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/era_credits.png'));
  });

  testWidgets('LA ERA CAMBIÓ: three lines and SEGUIR', (tester) async {
    var go = 0;
    await _pump(tester, EraChangedNotice(onContinue: () => go++));
    expect(find.text('LA ERA CAMBIO'), findsOneWidget);
    expect(find.textContaining('punto de inflexión'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/era_changed.png'));
    await tester.tap(find.byKey(const ValueKey('era-continue')));
    expect(go, 1);
  });
}
