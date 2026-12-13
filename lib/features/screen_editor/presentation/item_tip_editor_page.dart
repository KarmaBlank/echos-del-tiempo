import 'package:material_ui/material_ui.dart';

import '../../../app/design/design.dart';
import '../../../app/theme/retro_hover_card.dart';
import '../../../app/theme/retro_text.dart';
import '../../../app/theme/retro_type.dart';
import '../../../core/tip_layout/item_tip_layout.dart';
import '../../inventory/domain/item_names.dart';
import '../../inventory/domain/item_text.dart';
import 'item_tip_editor_controller.dart';

/// Editor names of the blocks (item_tip_blocks.md § 2).
const _blockLabels = {
  TipBlockId.header: 'Nombre y nivel',
  TipBlockId.kind: 'Rareza · tipo · peso · daño',
  TipBlockId.stats: 'ATQ / MAG',
  TipBlockId.requirements: 'Requisitos',
  TipBlockId.separator: 'Separador (línea)',
  TipBlockId.implicit: 'Implícito',
  TipBlockId.mods: 'Mods',
  TipBlockId.element: 'Elemento',
  TipBlockId.passive: 'Pasiva',
  TipBlockId.skills: 'Habilidades',
  TipBlockId.weight: 'Peso y forja',
  TipBlockId.origin: 'Oficio',
  TipBlockId.flavor: 'Historia',
};

const _placeLabels = {
  TipPlace.main: 'A LA VISTA',
  TipPlace.detail: 'MÁS DETALLE',
  TipPlace.hidden: 'OCULTO',
};

/// Editor → FICHAS (docs/specs/item_tip_blocks.md § 5): the blocks of the
/// weapon tooltip on the left, the tooltip live on the right.
class ItemTipEditorPage extends StatelessWidget {
  const ItemTipEditorPage({super.key, required this.c});
  final ItemTipEditorController c;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: c,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _toolbar(),
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 520, child: _blocks()),
                Expanded(child: _preview(context)),
              ]),
            ),
          ],
        ),
      );

  Widget _toolbar() => Padding(
        padding: EdgeInsets.all(DsSpace.sm),
        child: Row(children: [
          Text('FICHA DE ARMA', style: DsText.title()),
          SizedBox(width: DsSpace.md),
          if (c.message case final m?)
            Expanded(child: Text(retroText(m), style: DsText.detail()))
          else
            const Spacer(),
          DsButton('POR DEFECTO',
              size: DsButtonSize.compact,
              tooltip: 'Vuelve a la ficha estándar (sin guardar)',
              onPressed: c.layout == ItemTipLayout.standard ? null : c.reset),
          SizedBox(width: DsSpace.xs),
          DsButton('DESCARTAR',
              size: DsButtonSize.compact,
              tooltip: 'Vuelve a lo guardado',
              onPressed: c.dirty ? c.revert : null),
          SizedBox(width: DsSpace.xs),
          DsButton('GUARDAR',
              key: const ValueKey('tip-editor-save'),
              kind: DsButtonKind.primary,
              size: DsButtonSize.compact,
              tooltip: 'Escribe la ficha en el repo',
              onPressed: c.canSave ? c.save : null),
        ]),
      );

  Widget _blocks() => ListView(
        padding: EdgeInsets.all(DsSpace.sm),
        children: [
          for (final (i, b) in c.layout.blocks.indexed) _row(i, b),
        ],
      );

  Widget _row(int i, TipBlock b) {
    final last = c.layout.blocks.length - 1;
    return Container(
      key: ValueKey('tip-block-${b.id.name}'),
      margin: EdgeInsets.only(bottom: DsSpace.xs),
      padding: EdgeInsets.all(DsSpace.xs),
      color: c.selected == b.id ? DsColors.surfaceRaised : DsColors.surface,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: GestureDetector(
              onTap: () => c.select(b.id),
              child: Text(retroText(_blockLabels[b.id]!),
                  style: b.place == TipPlace.hidden
                      ? DsText.detail()
                      : DsText.body()),
            ),
          ),
          DsButton('SUBIR',
              size: DsButtonSize.compact,
              onPressed: i == 0 ? null : () => c.move(b.id, -1)),
          SizedBox(width: DsSpace.xs),
          DsButton('BAJAR',
              size: DsButtonSize.compact,
              onPressed: i == last ? null : () => c.move(b.id, 1)),
        ]),
        SizedBox(height: DsSpace.xs),
        Wrap(spacing: DsSpace.xs, runSpacing: DsSpace.xs, children: [
          for (final p in TipPlace.values)
            DsButton(_placeLabels[p]!,
                key: ValueKey('tip-block-${b.id.name}-${p.name}'),
                size: DsButtonSize.compact,
                selected: b.place == p,
                onPressed: () => c.place(b.id, p)),
          if (b.id == TipBlockId.requirements) ...[
            DsButton('SIEMPRE',
                size: DsButtonSize.compact,
                selected: b.when == TipWhen.always,
                tooltip: 'Muestra los requisitos aunque se cumplan',
                onPressed: () => c.when(TipWhen.always)),
            DsButton('SI FALTA ALGO',
                size: DsButtonSize.compact,
                selected: b.when == TipWhen.unmet,
                tooltip: 'Solo si el jugador no cumple algún requisito',
                onPressed: () => c.when(TipWhen.unmet)),
          ],
        ]),
      ]),
    );
  }

  Widget _preview(BuildContext context) {
    final parts = itemTipParts(c.rules, c.item,
        level: 50, attributes: c.attributes, layout: c.layout);
    return Padding(
      padding: EdgeInsets.all(DsSpace.md),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: DsSpace.xs, children: [
          for (final (i, s) in kItemTipSamples.indexed)
            DsButton(s.rarity.text.toUpperCase(),
                size: DsButtonSize.compact,
                selected: c.sample == i,
                tooltip: localItemName(c.rules.items, s),
                onPressed: () => c.pickSample(i)),
        ]),
        SizedBox(height: DsSpace.md),
        Text('Vista previa (pasá el mouse por lo subrayado)',
            style: DsText.detail()),
        SizedBox(height: DsSpace.xs),
        Container(
          key: const ValueKey('tip-editor-preview'),
          padding: EdgeInsets.all(DsSpace.sm),
          decoration: BoxDecoration(
              color: DsColors.surface,
              border: Border.all(color: DsColors.border)),
          child: RetroTipFolds(
              key: ValueKey('tip-preview-${c.sample}'),
              summary: parts.summary,
              sections: parts.sections,
              maxWidth: RetroType.width(context, RetroHoverCard.textWidth)),
        ),
      ]),
    );
  }
}
