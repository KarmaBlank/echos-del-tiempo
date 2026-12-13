import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/design/ds_button.dart';
import '../../../app/theme/proto_colors.dart';
import '../../../app/theme/retro_theme.dart';
import '../../../core/update/presentation/update_controller.dart';
import '../../../core/update/update_service.dart';

/// Version line and update button of Vigilia's title screen
/// (docs/specs/vigil_distribution.md § "Actualización en el juego").
/// Reuses the shared [UpdateController]; only the look and the texts
/// (`ui.survivor.update.*`) are Vigilia's own.
///
/// - Up to date / not checked: `v0.1.0` + `BUSCAR ACTUALIZACIÓN`.
/// - Newer release on the `vigil-v` channel: gold line + `ACTUALIZAR`.
/// - Downloading: percentage; installing: the game closes and the
///   installer reopens it.
/// - Offline / error: a muted line + `REINTENTAR`. Never blocks play.
class SurvivorUpdateBadge extends StatefulWidget {
  const SurvivorUpdateBadge(
      {super.key, required this.service, required this.t, this.autoCheck});

  final UpdateService service;

  /// `ui.survivor.<key>` lookup (SurvivorDeps.t).
  final String Function(String key, [Map<String, Object?> args]) t;

  /// Check on mount. `null`: only in release builds (what friends get).
  final bool? autoCheck;

  @override
  State<SurvivorUpdateBadge> createState() => _SurvivorUpdateBadgeState();
}

class _SurvivorUpdateBadgeState extends State<SurvivorUpdateBadge> {
  late final _c = UpdateController(widget.service);

  @override
  void initState() {
    super.initState();
    if (widget.autoCheck ?? kReleaseMode) _c.check();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _c,
        builder: (context, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_line(), style: _style()),
            if (_action() case final action?) ...[
              const SizedBox(width: 10),
              action,
            ],
          ],
        ),
      );

  String get _current => 'v${_c.service.currentVersion}';

  String _line() {
    final t = widget.t;
    final rel = _c.release;
    return switch (_c.phase) {
      UpdatePhase.idle => _current,
      UpdatePhase.checking => t('update.checking', {'current': _current}),
      UpdatePhase.upToDate => t('update.up_to_date', {'current': _current}),
      UpdatePhase.available => _c.service.canInstall
          ? t('update.available', {'version': 'v${rel!.version}'})
          : t('update.available_manual', {'version': 'v${rel!.version}'}),
      UpdatePhase.downloading =>
        t('update.downloading', {'percent': (_c.progress * 100).round()}),
      UpdatePhase.installing => t('update.installing'),
      UpdatePhase.failed => t('update.failed', {'current': _current}),
    };
  }

  TextStyle _style() => RetroType.style(RetroType.small,
      color: _c.phase == UpdatePhase.available
          ? ProtoColors.gold
          : RetroPalette.muted);

  Widget? _action() {
    final t = widget.t;
    DsButton button(String key, VoidCallback? onPressed,
            {DsButtonKind kind = DsButtonKind.secondary}) =>
        DsButton(t(key), size: DsButtonSize.compact, kind: kind, onPressed: onPressed);
    return switch (_c.phase) {
      UpdatePhase.idle || UpdatePhase.upToDate =>
        button('update.check', _c.check),
      UpdatePhase.available => _c.service.canInstall
          ? button('update.install', _c.update, kind: DsButtonKind.primary)
          : null,
      UpdatePhase.failed =>
        button('update.retry', _c.release == null ? _c.check : _c.update),
      UpdatePhase.checking ||
      UpdatePhase.downloading ||
      UpdatePhase.installing =>
        null,
    };
  }
}
