// Shared screens for the visual-rule tests (docs/specs/ui_visual_rules.md
// § 5): the inventory, PERSONAJE · ATRIBUTOS and the combat HUD, mounted
// like the app (real fonts, `RetroTextScale`) at a window size.
import 'package:echos_del_tiempo/core/i18n/i18n_providers.dart';
import 'package:echos_del_tiempo/core/settings/game_settings.dart';
import 'package:echos_del_tiempo/features/combat/presentation/battle_screen.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/character_panel.dart';
import 'package:echos_del_tiempo/features/world/presentation/hud/world_hud.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/sky.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../features/combat/big_party_ui_test.dart' show bigBattle;
import '../features/inventory/loot_fixtures.dart';
import '../features/panel_test_harness.dart';

/// Window sizes of the rules: 720p, 1080p, 1440p.
const ruleWindows = [Size(1280, 720), Size(1920, 1080), Size(2560, 1440)];

/// Text scale 100 / 150 / 200 % (the TAMAÑO DEL TEXTO setting).
const ruleTextSizes = [TextSize.normal, TextSize.huge, TextSize.enormous];

/// The screens every rule test mounts.
enum RuleScreen { inventory, attributes, combat, worldHud }

/// Mounts [screen] at [window] with [text] and [locale]; [name] is the
/// player's name (long names: `overflow_test`).
Future<void> pumpRuleScreen(WidgetTester tester, RuleScreen screen,
    {Size window = const Size(1280, 720),
    TextSize text = TextSize.normal,
    LocaleId locale = LocaleId.esAR,
    String name = 'Ana'}) async {
  PlayerProfile profile() {
    final p = lootWarrior();
    return name == 'Ana' ? p : p.copyWith(name: name);
  }

  final c = await pumpPanel(tester,
      profile: profile(),
      textSize: text,
      extraOverrides: [activeLocaleProvider.overrideWithValue(locale)],
      build: (v, c) => switch (screen) {
            RuleScreen.inventory => CharacterPanel(
                view: v, controller: c, initialTab: CharacterTab.inventory),
            RuleScreen.attributes => CharacterPanel(
                view: v, controller: c, initialTab: CharacterTab.attributes),
            RuleScreen.combat => () {
                final b = bigBattle(8);
                return BattleView(
                    battle: b,
                    canAct: true,
                    localId: b.currentId,
                    turnTimeLeft: 20,
                    onCommand: (_) => true);
              }(),
            // The framed world HUD in town (v0.49.88): top band with gold
            // and the day clock, quick bar, party, minimap, objectives.
            RuleScreen.worldHud =>
              WorldHud(view: v, controller: c, chatFocus: FocusNode()),
          });
  if (screen == RuleScreen.worldHud) {
    final v = c.view!;
    v.session.town = v.session.town
        .copyWith(sky: const SkyState(day: 144, clock: 0.3, seed: 3));
    final me = v.session.players[v.localId]!;
    me.profile = me.profile.copyWith(credits: 130982);
    c.advance(0.01);
  }
  tester.view.physicalSize = window;
  await tester.pump();
  await tester.pump();
}
