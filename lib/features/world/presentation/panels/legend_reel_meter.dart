import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../../../../game_engine/data/tuning_catalog.dart';
import '../world_strings.dart';

/// The long, hard reel of a raft legendary (trade_events.md § 2): a
/// marker bounces along the line faster than in normal fishing and the
/// zone is narrower; pulling inside the zone is a won round. The host
/// counts the rounds ([onRound]), this widget only draws and times.
class LegendReelMeter extends StatefulWidget {
  const LegendReelMeter({super.key, required this.onRound});

  final void Function(bool won) onRound;

  @override
  State<LegendReelMeter> createState() => _LegendReelMeterState();
}

class _LegendReelMeterState extends State<LegendReelMeter>
    with SingleTickerProviderStateMixin {
  static TuningDef get _t => tuning(TuningId.tradeEvents);
  late final AnimationController _a;
  int _round = 0;

  double get _zone => 0.3 * _t.d('legendZoneMult');
  double get _center => 0.2 + ((_round * 0.37) % 0.6);

  @override
  void initState() {
    super.initState();
    _a = AnimationController(
        vsync: this,
        duration: Duration(
            milliseconds: (1400 / _t.d('legendSpeedMult')).round()))
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  void _pull() {
    final x = _a.value;
    final won = (x - _center).abs() <= _zone / 2;
    widget.onRound(won);
    setState(() => _round++);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 16,
          child: LayoutBuilder(
            builder: (ctx, c) => AnimatedBuilder(
              animation: _a,
              builder: (ctx, _) {
                final w = c.maxWidth;
                return Stack(children: [
                  Positioned.fill(
                      child: Container(
                          decoration: BoxDecoration(
                              color: DsColors.surfaceSunken,
                              border: Border.all(color: DsColors.border)))),
                  Positioned(
                      left: (_center - _zone / 2) * w,
                      width: _zone * w,
                      top: 2,
                      bottom: 2,
                      child: Container(color: DsColors.textKey)),
                  Positioned(
                      left: _a.value * (w - 4),
                      width: 4,
                      top: 0,
                      bottom: 0,
                      child: Container(color: DsColors.textTitle)),
                ]);
              },
            ),
          ),
        ),
        SizedBox(height: DsSpace.xs),
        DsButton(context.t('ui.town.tev.pull'),
            key: const ValueKey('tev-pull'),
            kind: DsButtonKind.primary,
            onPressed: _pull),
      ],
    );
  }
}
