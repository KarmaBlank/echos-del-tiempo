import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/design/design.dart';
import '../../../app/theme/retro_text.dart';
import '../../../app/theme/retro_theme.dart' show RetroType;
import '../../../game_engine/data/ascension_catalog.dart';
import '../../../game_engine/models/character_colors.dart';
import '../../../game_engine/models/player_profile.dart';
import '../../ascension/domain/ascension_text.dart';
import '../../combat/presentation/game_sprites.dart';
import 'character_strings.dart';
import 'character_widgets.dart';

/// COLORES (docs/specs/character_colors.md § 5): big sprite and the three
/// poses on the left, one row of swatches per part on the right, AL AZAR
/// and ORIGINAL; CANCELAR / GUARDAR at the bottom. Pops the colours to
/// save, or `null` when cancelled.
class CharacterColorsScreen extends StatefulWidget {
  const CharacterColorsScreen({
    super.key,
    required this.profile,
    required this.name,
    required this.sprites,
    this.random,
    this.palette,
  });

  /// Swatches to offer; `null` = the sprites' ([GameSprites.palette]).
  final CharacterPalette? palette;

  final PlayerProfile profile;
  final String name;
  final GameSprites? sprites;

  /// AL AZAR's dice (tests inject a seeded one).
  final math.Random? random;

  static Future<CharacterColors?> open(BuildContext context,
          {required PlayerProfile profile,
          required String name,
          required GameSprites? sprites}) =>
      Navigator.of(context).push(MaterialPageRoute<CharacterColors>(
          builder: (_) => CharacterColorsScreen(
              profile: profile, name: name, sprites: sprites)));

  @override
  State<CharacterColorsScreen> createState() => _CharacterColorsScreenState();
}

class _CharacterColorsScreenState extends State<CharacterColorsScreen> {
  late CharacterColors _colors = widget.profile.colors;
  late final math.Random _rng = widget.random ?? math.Random();

  CharacterPalette get _palette =>
      widget.palette ?? widget.sprites?.palette ?? CharacterPalette.empty;

  void _random() => setState(() {
        var c = CharacterColors.original;
        for (final p in CharacterPart.values) {
          final row = _palette.swatches[p] ?? const <int>[];
          if (row.isNotEmpty) c = c.withPart(p, row[_rng.nextInt(row.length)]);
        }
        _colors = c;
      });

  @override
  Widget build(BuildContext context) {
    final s = charStrings(context);
    final p = widget.profile;
    final cur = ascensionFor(p.classId, p.ascension.id)?.id;
    final poses = <String?>[
      null,
      for (final a in ascensionsOf(p.classId)) a.id
    ];
    String poseName(String? id) => id == null
        ? s.t('ui.characters.colors.base')
        : ascensionFor(p.classId, id)?.name ?? id;
    final preview = DsDetailPane(
      key: const ValueKey('colors-preview'),
      body: Column(mainAxisSize: MainAxisSize.min, children: [
        CharacterFigure(
            key: const ValueKey('colors-big'),
            profile: p,
            sprites: widget.sprites,
            colors: _colors,
            size: RetroType.width(context, 160)),
        SizedBox(height: DsSpace.md),
        Wrap(spacing: DsSpace.sm, runSpacing: DsSpace.sm, children: [
          for (final a in poses)
            DsCard(
              key: ValueKey('colors-pose-${a ?? 'base'}'),
              selected: a == cur,
              padding: EdgeInsets.all(DsSpace.xs),
              child: CharacterFigure(
                  profile: p,
                  sprites: widget.sprites,
                  colors: _colors,
                  ascensionId: a ?? '',
                  size: RetroType.width(context, 56)),
            ),
        ]),
        SizedBox(height: DsSpace.sm),
        Text.rich(
          TextSpan(children: [
            for (final (i, a) in poses.indexed) ...[
              if (i > 0) const TextSpan(text: ' · '),
              TextSpan(
                  text: retroText(poseName(a)),
                  style: a == cur ? DsText.detail(DsColors.selected) : null),
            ],
          ]),
          textAlign: TextAlign.center,
          style: DsText.detail(DsColors.textSecondary),
        ),
      ]),
    );
    final parts = DsDetailPane(
      key: const ValueKey('colors-parts'),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(s.t('ui.characters.colors.parts'),
              style: DsText.subtitle(DsColors.textSubtitle)),
          SizedBox(height: DsSpace.sm),
          for (final part in CharacterPart.values)
            Padding(
              padding: EdgeInsets.only(bottom: DsSpace.sm),
              child: Row(children: [
                SizedBox(
                  width: RetroType.width(context, 110),
                  child: Text(s.t('ui.characters.colors.part.${part.name}'),
                      style: DsText.body()),
                ),
                Expanded(
                  child: Wrap(
                      spacing: DsSpace.xs,
                      runSpacing: DsSpace.xs,
                      children: [
                        for (final (i, c)
                            in (_palette.swatches[part] ?? const <int>[])
                                .indexed)
                          DsSwatch(Color(c),
                              key: ValueKey('colors-${part.name}-$i'),
                              selected: _colors[part] == c,
                              onTap: () => setState(
                                  () => _colors = _colors.withPart(part, c))),
                      ]),
                ),
              ]),
            ),
        ],
      ),
      actions: Wrap(spacing: DsSpace.sm, runSpacing: DsSpace.sm, children: [
        DsButton(s.t('ui.characters.colors.random'),
            key: const ValueKey('colors-random'), onPressed: _random),
        DsButton(s.t('ui.characters.colors.original'),
            key: const ValueKey('colors-original'),
            onPressed: _colors.isEmpty
                ? null
                : () => setState(() => _colors = CharacterColors.original)),
      ]),
    );
    return Scaffold(
      backgroundColor: DsColors.background,
      body: SafeArea(
        child: DsPickerTemplate(
          crumbs: [
            s.t('ui.characters.colors.crumb_character'),
            widget.name,
            s.t('ui.characters.colors.title'),
          ],
          counter: s.t('ui.characters.colors.shared'),
          grid: preview,
          detail: parts,
          detailFraction: 0.6,
          back: DsButton(s.t('ui.characters.colors.cancel'),
              key: const ValueKey('colors-cancel'),
              onPressed: () => Navigator.of(context).pop()),
          primary: DsButton(s.t('ui.characters.colors.save'),
              key: const ValueKey('colors-save'),
              kind: DsButtonKind.primary,
              onPressed: () => Navigator.of(context).pop(_colors)),
        ),
      ),
    );
  }
}
