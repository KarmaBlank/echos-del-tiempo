import 'package:flutter/widgets.dart';

import '../../../../app/design/ds_button.dart';
import '../../../../app/design/ds_components.dart';
import '../../../../app/design/ds_tokens.dart';
import '../../../../game_engine/models/sky.dart';
import '../../../../game_engine/rules/trailer_cheats.dart';
import '../../../../game_engine/rules/world_zoom_rules.dart';
import '../map/map_game.dart';
import '../session_controller.dart';
import '../../../../core/trailer/clean_frame.dart';

/// Estado de presentación del modo tráiler (docs/specs/trailer_mode.md
/// § 2): sin persistencia, vuelve a cero al cerrar el juego.
abstract final class TrailerUi {
  /// Panel F9 abierto.
  static final open = ValueNotifier<bool>(false);

  /// HUD oculto para tomas limpias.
  static final hideHud = CleanFrame.on;

  /// Clic izquierdo en el mapa: teletransportar.
  static bool clickTeleport = false;

  static int tab = 0;
  static Season? season;
  static int? hour; // índice en [hours]
  static Weather? weather;

  /// Horas del panel como fracción del día completo (luz + noche).
  static const hours = <(String, double)>[
    ('AMANECER', 0.02),
    ('DIA', 0.25),
    ('ATARDECER', 0.5),
    ('NOCHE', 0.75),
  ];
}

/// Organismo: el panel F9 del modo tráiler (mockup aprobado,
/// `docs/preview/mockup_trailer_mode.png`). A la derecha, no modal.
class TrailerPanel extends StatefulWidget {
  const TrailerPanel({super.key, required this.controller, this.game});

  final SessionController controller;
  final MapGame? game;

  @override
  State<TrailerPanel> createState() => _TrailerPanelState();
}

class _TrailerPanelState extends State<TrailerPanel> {
  SessionController get c => widget.controller;

  static const _tabs = ['MUNDO', 'CAMARA', 'PESCA', 'GRANJA', 'PELEA'];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 460,
      padding: EdgeInsets.all(DsSpace.md),
      decoration: BoxDecoration(
          color: DsColors.surface,
          border: Border.all(color: DsColors.selected, width: 2)),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              Expanded(
                  child: Text('MODO TRAILER',
                      style: DsText.title(DsColors.selected))),
              Text('F9 CERRAR', style: DsText.detail(DsColors.textSecondary)),
            ]),
            SizedBox(height: DsSpace.sm),
            DsTabBar(
                dense: true,
                tabs: [for (final t in _tabs) DsTab(t)],
                index: TrailerUi.tab,
                onChanged: (i) => setState(() => TrailerUi.tab = i)),
            SizedBox(height: DsSpace.sm),
            ...switch (TrailerUi.tab) {
              0 => _world(),
              1 => _camera(),
              2 => _fishing(),
              3 => _farm(),
              _ => _battle(),
            },
            SizedBox(height: DsSpace.md),
            Text('Solo build de desarrollo: no se publica.',
                style: DsText.detail(DsColors.textSecondary)),
          ],
        ),
      ),
    );
  }

  /// Grilla de 4 columnas (regla: ítems en grilla, nunca listas).
  Widget _grid(List<Widget> items) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 4) {
      rows.add(Padding(
        padding: EdgeInsets.only(bottom: DsSpace.xs),
        child: Row(children: [
          for (var j = i; j < i + 4; j++) ...[
            if (j > i) SizedBox(width: DsSpace.xs),
            Expanded(child: j < items.length ? items[j] : const SizedBox()),
          ]
        ]),
      ));
    }
    return Column(children: rows);
  }

  Widget _btn(String label, VoidCallback onTap, {bool on = false}) =>
      DsButton(label,
          size: DsButtonSize.compact,
          selected: on,
          onPressed: () => setState(onTap));

  Widget _toggle(String label, bool on, ValueChanged<bool> set) =>
      _btn(label, () => set(!on), on: on);

  List<Widget> _world() => [
        const DsSectionHeader('ESTACION'),
        _grid([
          for (final s in Season.values)
            _btn(s.label.toUpperCase(), () {
              TrailerUi.season = s;
              c.trailerSeason(s);
            }, on: TrailerUi.season == s),
        ]),
        const DsSectionHeader('HORA'),
        _grid([
          for (var i = 0; i < TrailerUi.hours.length; i++)
            _btn(TrailerUi.hours[i].$1, () {
              final again = TrailerUi.hour == i;
              TrailerUi.hour = again ? null : i;
              c.trailerHoldClock(again ? null : TrailerUi.hours[i].$2);
            }, on: TrailerUi.hour == i),
        ]),
        const DsSectionHeader('CLIMA'),
        _grid([
          for (final w in const [
            Weather.despejado,
            Weather.lluvia,
            Weather.tormenta,
            Weather.snow,
          ])
            _btn(w.label.toUpperCase(), () {
              final again = TrailerUi.weather == w;
              TrailerUi.weather = again ? null : w;
              TrailerCheats.weather = TrailerUi.weather;
            }, on: TrailerUi.weather == w),
        ]),
        const DsSectionHeader('MOVIMIENTO'),
        _grid([
          _toggle('ATRAVESAR', TrailerCheats.noclip,
              (v) => TrailerCheats.noclip = v),
          _toggle('CLIC: IR', TrailerUi.clickTeleport,
              (v) => TrailerUi.clickTeleport = v),
        ]),
        const DsSectionHeader('IR A'),
        _grid([
          for (final e in c.trailerSpots.entries)
            _btn(e.key, () => c.trailerTeleportTile(e.value.$1, e.value.$2)),
        ]),
      ];

  List<Widget> _camera() {
    final g = widget.game;
    return [
      const DsSectionHeader('ZOOM'),
      _grid([
        _btn('ALEJAR', () {
          if (g != null) {
            g.worldZoomLevel = WorldZoomRules.clampLevel(g.worldZoomLevel - 1);
          }
        }),
        _btn('ACERCAR', () {
          if (g != null) {
            g.worldZoomLevel = WorldZoomRules.clampLevel(g.worldZoomLevel + 1);
          }
        }),
      ]),
      const DsSectionHeader('TOMA'),
      _grid([
        _toggle('OCULTAR HUD', TrailerUi.hideHud.value,
            (v) => TrailerUi.hideHud.value = v),
      ]),
    ];
  }

  List<Widget> _fishing() => [
        const DsSectionHeader('PESCA'),
        _grid([
          _toggle('PICA YA', TrailerCheats.instantBite,
              (v) => TrailerCheats.instantBite = v),
          _toggle('SACA SOLO', TrailerCheats.autoLand,
              (v) => TrailerCheats.autoLand = v),
        ]),
      ];

  List<Widget> _farm() => [
        const DsSectionHeader('GRANJA'),
        _grid([
          _btn('SEMILLAS', c.trailerGiveSeeds),
          _btn('CRECER YA', c.trailerGrowAll),
          _btn('+5000 ORO', () => c.trailerGiveGold(5000)),
          _btn('BOMBAS', c.trailerGiveMineSupplies),
        ]),
        const DsSectionHeader('MINA'),
        _grid([
          _toggle('MINA CLARA', TrailerCheats.mineLit,
              (v) => TrailerCheats.mineLit = v),
          _toggle('PICA RAPIDO', TrailerCheats.instantDig,
              (v) => TrailerCheats.instantDig = v),
        ]),
      ];

  List<Widget> _battle() => [
        const DsSectionHeader('PELEA'),
        _grid([
          _btn('ULT 100%', c.trailerFullUlt),
        ]),
      ];
}
