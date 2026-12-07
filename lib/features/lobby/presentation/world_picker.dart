import '../../world/domain/town_names.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/design/design.dart';
import '../../../app/theme/panel_frame.dart';
import '../../../app/theme/proto_colors.dart';
import '../../../app/theme/retro_text.dart';
import '../../../core/i18n/i18n_providers.dart';
import '../../../game_engine/rules/renown_rules.dart';
import '../../../app/theme/retro_theme.dart' show RetroType;
import '../../../game_engine/models/world_save.dart';
import '../../characters/presentation/character_widgets.dart';
import 'lobby_strings.dart';
import 'worlds_providers.dart';

/// Elegir mundo en el título (town_loop.md § 11c, title_screen.md § 2):
/// plantilla PICKER (v0.49.90) con una tarjeta por mundo y la tarjeta
/// punteada CREAR MUNDO a la izquierda, y el detalle del elegido con
/// RENOMBRAR / BORRAR (con confirmación) a la derecha. La etiqueta no
/// bloquea nada: con cualquier mundo se puede JUGAR SOLO o ABRIR SALA.
class WorldPicker extends ConsumerWidget {
  const WorldPicker({
    super.key,
    this.busy = false,
    this.crumbs = const [],
    this.back = const SizedBox.shrink(),
    this.primary,
    this.status,
    this.notice,
  });

  final bool busy;
  final List<String> crumbs;
  final Widget back;
  final Widget? primary;
  final Widget? status;
  final Widget? notice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(worldBookProvider);
    final ctl = ref.read(worldBookProvider.notifier);
    final sel = book?.selected;
    Future<void> create() async {
      final r = await _dialog<(String, WorldLabel)>(
          context, (_) => const _CreateWorldDialog());
      if (r != null) await ctl.create(r.$1, r.$2);
    }

    final grid = book == null
        ? Text(ref.t('ui.lobby.world.loading'), style: DsText.detail())
        : DsPickerGrid(key: const ValueKey('world-picker'), columns: 3, children: [
            for (final w in book.worlds)
              DsCard(
                key: ValueKey('world-${w.id}'),
                selected: w.id == book.selectedId,
                onTap: busy ? null : () => unawaited(ctl.select(w.id)),
                padding: EdgeInsets.all(DsSpace.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(retroText(w.name),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DsText.subtitle(w.id == book.selectedId
                            ? DsColors.selected
                            : DsColors.textTitle)),
                    SizedBox(height: DsSpace.xs),
                    Text(retroText(_townLine(ref, w)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DsText.detail(DsColors.textSecondary)),
                  ],
                ),
              ),
            DsAddCard(ref.t('ui.lobby.world.create_card'),
                key: const ValueKey('world-create'),
                height: RetroType.width(context, 64),
                onTap: busy ? null : () => unawaited(create())),
          ]);
    final detail = DsDetailPane(
      key: const ValueKey('world-detail'),
      body: sel == null
          ? Text(ref.t('ui.lobby.world.none'), style: DsText.meta())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(retroText(sel.name.toUpperCase()),
                    key: const ValueKey('world-detail-name'),
                    textAlign: TextAlign.center,
                    style: DsText.heading()),
                SizedBox(height: DsSpace.md),
                DsPickerFact(ref.t('ui.lobby.world.fact_town'),
                    _townLine(ref, sel)),
                if (sel.town.openZone > 0)
                  DsPickerFact(ref.t('ui.lobby.world.fact_zone'),
                      '${sel.town.openZone}'),
                DsPickerFact(ref.t('ui.lobby.world.fact_label'), sel.label.tr),
                DsPickerFact(ref.t('ui.lobby.world.fact_created'),
                    _date(sel.created)),
              ],
            ),
      actions: Wrap(spacing: DsSpace.sm, runSpacing: DsSpace.sm, children: [
        DsButton(ref.t('ui.lobby.world.rename'),
            key: const ValueKey('world-rename'),
            onPressed: busy || sel == null
                ? null
                : () async {
                    final n = await _dialog<String>(
                        context, (_) => _RenameWorldDialog(sel));
                    if (n != null) await ctl.rename(sel.id, n);
                  }),
        DsButton(ref.t('ui.lobby.world.delete'),
            key: const ValueKey('world-delete'),
            accent: DsColors.danger,
            onPressed: busy || sel == null
                ? null
                : () async {
                    final ok = await _dialog<bool>(
                        context, (_) => _DeleteWorldDialog(sel));
                    if (ok ?? false) await ctl.remove(sel.id);
                  }),
      ]),
    );
    return DsPickerTemplate(
      crumbs: crumbs,
      counter: book == null
          ? null
          : ref.t('ui.lobby.world.counter', {'count': book.worlds.length}),
      notice: notice,
      grid: grid,
      detail: detail,
      back: back,
      primary: primary,
      status: status,
    );
  }

  /// "Aldea · 14 habitantes": the town tier and its residents.
  static String _townLine(WidgetRef ref, WorldSave w) {
    final tier = RenownRules.townTier(w.town).tier?.name.text ?? '';
    final n = RenownRules.residents(w.town);
    final people = ref.t('ui.lobby.world.residents', {'n': n});
    return tier.isEmpty ? people : '$tier · $people';
  }

  static String _date(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.day)}/${two(t.month)}/${two(t.year % 100)}';
  }
}

Future<T?> _dialog<T>(BuildContext context, WidgetBuilder builder) =>
    showDialog<T>(
      context: context,
      barrierColor: ProtoColors.scrim(0.6),
      builder: (ctx) =>
          Material(type: MaterialType.transparency, child: builder(ctx)),
    );

class _CreateWorldDialog extends StatefulWidget {
  const _CreateWorldDialog();

  @override
  State<_CreateWorldDialog> createState() => _CreateWorldDialogState();
}

class _CreateWorldDialogState extends State<_CreateWorldDialog> {
  final _name = TextEditingController();
  var _label = WorldLabel.cooperativo;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _ok() => Navigator.of(context).pop((_name.text, _label));

  @override
  Widget build(BuildContext context) {
    final s = lobbyStrings(context);
    return PanelFrame(
      key: const ValueKey('world-create-dialog'),
      title: s.t('ui.lobby.world.create_title'),
      width: 480,
      onClose: () => Navigator.of(context).pop(),
      actions: [
        PanelButton(s.t('ui.lobby.world.cancel'),
            key: const ValueKey('world-create-cancel'),
            onPressed: () => Navigator.of(context).pop()),
        PanelButton(s.t('ui.lobby.world.create'),
            key: const ValueKey('world-create-ok'), onPressed: _ok),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(s.t('ui.lobby.world.name_label')),
            const SizedBox(width: 8),
            Expanded(
              child: RetroTextField(
                key: const ValueKey('world-create-name'),
                controller: _name,
                autofocus: true,
                hint: s.t('ui.lobby.world.name_hint'),
                maxLength: WorldSave.maxName,
                onSubmitted: (_) => _ok(),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final l in WorldLabel.values)
              PanelButton(l.tr.toUpperCase(),
                  key: ValueKey('world-label-${l.name}'),
                  selected: _label == l,
                  onPressed: () => setState(() => _label = l)),
          ]),
          const SizedBox(height: 8),
          Text(retroText(s.t('ui.lobby.world.label_note')),
              style: DsText.muted()),
        ],
      ),
    );
  }
}

class _RenameWorldDialog extends StatefulWidget {
  const _RenameWorldDialog(this.world);
  final WorldSave world;

  @override
  State<_RenameWorldDialog> createState() => _RenameWorldDialogState();
}

class _RenameWorldDialogState extends State<_RenameWorldDialog> {
  late final _name = TextEditingController(text: widget.world.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _ok() => Navigator.of(context).pop(_name.text);

  @override
  Widget build(BuildContext context) {
    final s = lobbyStrings(context);
    return PanelFrame(
      key: const ValueKey('world-rename-dialog'),
      title: s.t('ui.lobby.world.rename_title'),
      width: 420,
      onClose: () => Navigator.of(context).pop(),
      actions: [
        PanelButton(s.t('ui.lobby.world.cancel'),
            onPressed: () => Navigator.of(context).pop()),
        PanelButton(s.t('ui.lobby.world.save'),
            key: const ValueKey('world-rename-ok'), onPressed: _ok),
      ],
      child: RetroTextField(
        key: const ValueKey('world-rename-field'),
        controller: _name,
        autofocus: true,
        maxLength: WorldSave.maxName,
        onSubmitted: (_) => _ok(),
      ),
    );
  }
}

class _DeleteWorldDialog extends StatelessWidget {
  const _DeleteWorldDialog(this.world);
  final WorldSave world;

  @override
  Widget build(BuildContext context) {
    final s = lobbyStrings(context);
    return PanelFrame(
      key: const ValueKey('world-delete-dialog'),
      title: s.t('ui.lobby.world.delete_title'),
      width: 520,
      onClose: () => Navigator.of(context).pop(false),
      actions: [
        PanelButton(s.t('ui.lobby.world.cancel'),
            key: const ValueKey('world-delete-cancel'),
            onPressed: () => Navigator.of(context).pop(false)),
        PanelButton(s.t('ui.lobby.world.delete'),
            key: const ValueKey('world-delete-ok'),
            accent: ProtoColors.red,
            onPressed: () => Navigator.of(context).pop(true)),
      ],
      child: Text(
          retroText(s.t('ui.lobby.world.delete_body', {'name': world.name})),
          style: const TextStyle(color: DsColors.textKey)),
    );
  }
}
