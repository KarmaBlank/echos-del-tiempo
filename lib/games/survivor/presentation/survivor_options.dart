import 'package:material_ui/material_ui.dart' hide Element;

import '../../../app/design/ds_button.dart';
import '../../../app/theme/proto_colors.dart';
import '../../../app/theme/retro_theme.dart';
import 'survivor_audio.dart';

/// Options (survivor.md § 13.12): volumes, mute and fullscreen. Opened
/// from the title and from the pause menu; everything is saved at once.
class SurvivorOptionsDialog extends StatefulWidget {
  const SurvivorOptionsDialog({super.key, required this.audio, required this.t});

  final SurvivorAudio audio;
  final String Function(String key) t;

  static Future<void> open(
          BuildContext context, SurvivorAudio audio, String Function(String) t) =>
      showDialog<void>(
          context: context,
          barrierColor: const Color(0xAA000000),
          builder: (_) => SurvivorOptionsDialog(audio: audio, t: t));

  @override
  State<SurvivorOptionsDialog> createState() => _OptionsState();
}

class _OptionsState extends State<SurvivorOptionsDialog> {
  SurvivorAudio get a => widget.audio;

  TextStyle _st(double size, Color c) => RetroType.style(size, color: c);

  Widget _row(String label, Widget control) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          SizedBox(
              width: 150,
              child: Text(label, style: _st(RetroType.body, ProtoColors.cream))),
          Expanded(child: control),
        ]),
      );

  Widget _slider(double v, void Function(double) set) {
    final muted = a.current.muted;
    final color = muted ? ProtoColors.dim : ProtoColors.gold;
    return Row(children: [
      Expanded(
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: color,
            inactiveTrackColor: ProtoColors.barBg,
            thumbColor: color,
            overlayShape: SliderComponentShape.noOverlay,
            trackHeight: 6,
            thumbShape: const RoundSliderThumbShape(
                enabledThumbRadius: 6, elevation: 0, pressedElevation: 0),
            trackShape: const RectangularSliderTrackShape(),
          ),
          child: SizedBox(
            height: 28,
            child: Slider(
              value: v,
              divisions: 20,
              onChanged: (x) => setState(() {
                set(x);
                a.settings.preview();
              }),
              onChangeEnd: (_) => a.settings.commit(),
            ),
          ),
        ),
      ),
      SizedBox(
          width: 48,
          child: Text('${(v * 100).round()}%',
              textAlign: TextAlign.right, style: _st(RetroType.body, color))),
    ]);
  }

  Widget _toggle(bool on, VoidCallback flip) => Align(
        alignment: Alignment.centerLeft,
        child: DsButton(on ? widget.t('options.on') : widget.t('options.off'),
            size: DsButtonSize.compact,
            kind: on ? DsButtonKind.primary : DsButtonKind.secondary,
            onPressed: flip),
      );

  @override
  Widget build(BuildContext context) {
    final s = a.current;
    final c = a.settings;
    return Center(
      child: Container(
        width: 480,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xF0101428),
          border: Border.all(color: ProtoColors.gold, width: 2),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.t('options.title'),
                style: _st(RetroType.heading, ProtoColors.gold)),
            const SizedBox(height: 12),
            _row(widget.t('options.master'), _slider(s.masterVolume, c.setMaster)),
            _row(widget.t('options.music'), _slider(s.musicVolume, c.setMusic)),
            _row(widget.t('options.sfx'), _slider(s.sfxVolume, c.setSfx)),
            _row(widget.t('options.mute'),
                _toggle(s.muted, () async {
                  await c.toggleMute();
                  setState(() {});
                })),
            _row(widget.t('options.fullscreen'),
                _toggle(a.fullscreen, () async {
                  await a.setFullscreen(!a.fullscreen);
                  setState(() {});
                })),
            const SizedBox(height: 14),
            DsButton(widget.t('options.close'),
                kind: DsButtonKind.primary,
                onPressed: () => Navigator.pop(context)),
          ]),
        ),
      ),
    );
  }
}
