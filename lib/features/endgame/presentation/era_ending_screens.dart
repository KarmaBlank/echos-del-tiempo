import 'package:material_ui/material_ui.dart';

import '../../../app/design/design.dart';
import '../../../app/theme/proto_colors.dart';
import '../../../app/theme/retro_text.dart';
import '../../../core/i18n/catalog_names.dart';
import '../../../core/i18n/game_text.dart';
import '../../../game_engine/models/era_ending.dart';
import '../../combat/presentation/game_sprites.dart';

/// The end of the era (docs/specs/ending.md § 6): HÉROES DE LA ERA, the
/// credits and LA ERA CAMBIÓ. Visual only: the world screen decides when
/// each one shows and what the buttons do.

String _t(String key, [Map<String, Object?> args = const {}]) =>
    GameText.t(key, args);

/// The highlight line of [h], or `null` (ending.md § 2.2).
String? eraHighlightText(EraHero h) => switch (h.highlight) {
      EraHighlight.none => null,
      EraHighlight.damage => _t('ui.endgame.ending.hl.damage', {'n': h.value}),
      EraHighlight.finalBlow => _t('ui.endgame.ending.hl.final_blow'),
      EraHighlight.healing =>
        _t('ui.endgame.ending.hl.healing', {'n': h.value}),
    };

/// Organism: one hero card (sprite, name, class · level, highlight).
class EraHeroCard extends StatelessWidget {
  const EraHeroCard({super.key, required this.hero, this.sprites});

  final EraHero hero;
  final GameSprites? sprites;

  @override
  Widget build(BuildContext context) {
    final hl = eraHighlightText(hero);
    return DsCard(
      key: ValueKey('era-hero-${hero.id}'),
      selected: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DsSpriteIcon(sprites?.heroFor(hero.classId, hero.ascensionId),
              size: DsSizes.iconLg * 1.5),
          SizedBox(height: DsSpace.sm),
          Text(retroText(hero.name.toUpperCase()),
              textAlign: TextAlign.center, style: DsText.heading()),
          SizedBox(height: DsSpace.xs),
          Text(
              _t('ui.endgame.ending.class_level',
                  {'cls': classNameTr(hero.classId), 'level': hero.level}),
              textAlign: TextAlign.center,
              style: DsText.detail()),
          if (hl != null) ...[
            SizedBox(height: DsSpace.xs),
            Text(hl, textAlign: TextAlign.center, style: DsText.accent()),
          ],
        ],
      ),
    );
  }
}

/// HÉROES DE LA ERA (ending.md § 6.1).
class EraHeroesScreen extends StatelessWidget {
  const EraHeroesScreen({
    super.key,
    required this.ending,
    required this.onCredits,
    required this.onClose,
    this.sprites,
    this.replay = false,
  });

  final EraEnding ending;
  final GameSprites? sprites;
  final VoidCallback onCredits, onClose;

  /// Watched again from the journal: the second button only closes.
  final bool replay;

  @override
  Widget build(BuildContext context) {
    return DsCeremonyTemplate(
      key: const ValueKey('era-heroes'),
      kicker: _t('ui.endgame.ending.fell'),
      title: _t('ui.endgame.ending.heroes'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: DsSpace.md,
            runSpacing: DsSpace.md,
            alignment: WrapAlignment.center,
            children: [
              for (final h in ending.heroes)
                SizedBox(
                    width: DsSizes.detailPaneWidth * 0.62,
                    child: EraHeroCard(hero: h, sprites: sprites)),
            ],
          ),
          SizedBox(height: DsSpace.md),
          Text(
              _t('ui.endgame.ending.summary',
                  {'days': ending.day, 'bosses': ending.bosses}),
              key: const ValueKey('era-summary'),
              textAlign: TextAlign.center,
              style: DsText.body()),
        ],
      ),
      actions: [
        DsButton(_t('ui.endgame.ending.credits'),
            key: const ValueKey('era-credits'),
            kind: DsButtonKind.primary,
            autofocus: true,
            onPressed: onCredits),
        DsButton(
            _t(replay
                ? 'ui.endgame.ending.close'
                : 'ui.endgame.ending.to_town'),
            key: const ValueKey('era-to-town'),
            onPressed: onClose),
      ],
    );
  }
}

/// The credits (ending.md § 6.2): they rise slowly over the town; SALTEAR
/// in a corner. [reduceMotion] shows them still.
class EraCredits extends StatefulWidget {
  const EraCredits(
      {super.key,
      required this.onDone,
      this.reduceMotion = false,
      this.duration = const Duration(seconds: 24)});

  final VoidCallback onDone;
  final bool reduceMotion;
  final Duration duration;

  @override
  State<EraCredits> createState() => _EraCreditsState();
}

class _EraCreditsState extends State<EraCredits>
    with SingleTickerProviderStateMixin {
  late final AnimationController _a =
      AnimationController(vsync: this, duration: widget.duration);

  @override
  void initState() {
    super.initState();
    if (widget.reduceMotion) {
      _a.value = 0.5;
    } else {
      _a.forward().whenComplete(() {
        if (mounted) widget.onDone();
      });
    }
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lines = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(retroText(_t('ui.endgame.ending.credits.title')),
            textAlign: TextAlign.center, style: DsText.display()),
        SizedBox(height: DsSpace.xl),
        Text(retroText(_t('ui.endgame.ending.credits.role')),
            textAlign: TextAlign.center, style: DsText.subtitle()),
        SizedBox(height: DsSpace.sm),
        Text(retroText(_t('ui.endgame.ending.credits.author')),
            textAlign: TextAlign.center, style: DsText.title()),
        SizedBox(height: DsSpace.xl),
        Text(retroText(_t('ui.endgame.ending.credits.thanks')),
            textAlign: TextAlign.center,
            style: DsText.title(DsColors.reward)),
      ],
    );
    return Stack(
      key: const ValueKey('era-credits-roll'),
      children: [
        Positioned.fill(child: ColoredBox(color: ProtoColors.scrim(0.45))),
        if (widget.reduceMotion)
          Positioned.fill(child: Center(child: lines))
        else
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, box) => AnimatedBuilder(
              animation: _a,
              builder: (_, child) => Transform.translate(
                // From below the screen to above it.
                offset: Offset(0, box.maxHeight * (0.9 - 1.6 * _a.value)),
                child: child,
              ),
              child: Align(alignment: Alignment.topCenter, child: lines),
            ),
          ),
        ),
        Positioned(
          right: DsSpace.md,
          bottom: DsSpace.md,
          child: DsButton(_t('ui.endgame.ending.skip'),
              key: const ValueKey('era-skip'), onPressed: widget.onDone),
        ),
      ],
    );
  }
}

/// LA ERA CAMBIÓ (ending.md § 6.3): what goes on after the end.
class EraChangedNotice extends StatelessWidget {
  const EraChangedNotice({super.key, required this.onContinue});

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return DsCeremonyTemplate(
      key: const ValueKey('era-changed'),
      title: _t('ui.endgame.ending.changed'),
      maxWidth: 760,
      scrim: 0.5,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_t('ui.endgame.ending.changed.lead'), style: DsText.body()),
          SizedBox(height: DsSpace.sm),
          for (final k in const ['l1', 'l2', 'l3'])
            Padding(
              padding: EdgeInsets.only(bottom: DsSpace.xs),
              child: Text(_t('ui.endgame.ending.changed.$k'),
                  style: DsText.detail()),
            ),
        ],
      ),
      actions: [
        DsButton(_t('ui.endgame.ending.continue'),
            key: const ValueKey('era-continue'),
            kind: DsButtonKind.primary,
            autofocus: true,
            onPressed: onContinue),
      ],
    );
  }
}
