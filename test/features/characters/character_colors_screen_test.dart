import 'dart:io';
import 'dart:math' as math;

import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:echos_del_tiempo/app/theme/retro_theme.dart';
import 'package:echos_del_tiempo/features/characters/presentation/character_colors_screen.dart';
import 'package:echos_del_tiempo/game_engine/models/character_colors.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// docs/specs/character_colors.md § 5
void main() {
  final palette = CharacterPalette.parse(
      File('assets/sprites/character_palettes.yaml').readAsStringSync());

  Future<List<CharacterColors?>> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final results = <CharacterColors?>[];
    final profile =
        PlayerProfile(name: 'Ana', classId: 'guerrero', level: 1, xp: 0);
    await tester.pumpWidget(MaterialApp(
      theme: DsTheme.apply(RetroTheme.build()),
      home: Builder(
        builder: (context) => TextButton(
          key: const ValueKey('go'),
          onPressed: () async {
            results.add(await Navigator.of(context).push(
                MaterialPageRoute<CharacterColors>(
                    builder: (_) => CharacterColorsScreen(
                        profile: profile,
                        name: 'Ana',
                        sprites: null,
                        palette: palette,
                        random: math.Random(1)))));
          },
          child: const Text('go'),
        ),
      ),
    ));
    await tester.tap(find.byKey(const ValueKey('go')));
    await tester.pumpAndSettle();
    return results;
  }

  testWidgets('pick a swatch and save', (tester) async {
    final results = await open(tester);
    expect(tester.takeException(), isNull);
    for (final p in CharacterPart.values) {
      expect(find.byKey(ValueKey('colors-${p.name}-9')), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('colors-hair-4')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('colors-save')));
    await tester.pumpAndSettle();
    expect(results.single![CharacterPart.hair],
        palette.swatches[CharacterPart.hair]![4]);
    expect(results.single!.picks.length, 1);
  });

  testWidgets('random fills every part; original clears; cancel = null',
      (tester) async {
    final results = await open(tester);
    await tester.tap(find.byKey(const ValueKey('colors-random')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('colors-original')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('colors-random')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('colors-save')));
    await tester.pumpAndSettle();
    expect(results.single!.picks.length, CharacterPart.values.length);

    await tester.tap(find.byKey(const ValueKey('go')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('colors-cancel')));
    await tester.pumpAndSettle();
    expect(results.last, isNull);
  });
}
