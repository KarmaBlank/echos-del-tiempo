import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../../../../app/theme/retro_text.dart';
import '../../../../app/theme/retro_type.dart';
import '../../../../game_engine/models/battle_state.dart';
import '../../../../game_engine/models/duel.dart';
import '../../../../game_engine/models/game_session.dart';
import '../../../../game_engine/models/session_action.dart';
import '../../../../game_engine/models/tournament.dart';
import '../../../../game_engine/rules/duel_rules.dart';
import '../../../combat/presentation/game_sprites.dart';
import '../../../combat/presentation/hero_figure.dart';
import '../../domain/tourney_text.dart';
import '../session_controller.dart';
import '../session_view.dart';
import '../world_strings.dart';

/// Atom: seconds that count down on their own while [on]. [seconds] is
/// what the host last sent.
class SecondsLeft extends StatefulWidget {
  const SecondsLeft(
      {super.key, required this.seconds, required this.on, required this.text});

  final int seconds;
  final bool on;
  final String Function(int left) text;

  @override
  State<SecondsLeft> createState() => _SecondsLeftState();
}

class _SecondsLeftState extends State<SecondsLeft> {
  late int _left = widget.seconds;
  Timer? _timer;

  void _sync() {
    if (widget.on && _left > 0) {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (_left > 0) setState(() => _left--);
        if (_left == 0) _stop();
      });
    } else {
      _stop();
    }
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(SecondsLeft old) {
    super.didUpdateWidget(old);
    if (old.seconds != widget.seconds || old.on != widget.on) {
      _left = widget.seconds;
    }
    _sync();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(retroText(widget.text(_left)),
      textAlign: TextAlign.center, style: DsText.body(DsColors.warning));
}

/// Atom: the hero of a class in a square of [size].
class ClassPortrait extends ConsumerWidget {
  const ClassPortrait(this.classId, {super.key, this.size = 30});

  final String? classId;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = classId;
    final img = id == null
        ? null
        : ref.watch(gameSpritesProvider).valueOrNull?.heroFor(id, null);
    return SizedBox.square(
      dimension: size,
      child: img == null
          ? null
          : HeroFigure(img,
              classId: id!, weaponType: null, size: Size.square(size)),
    );
  }
}

/// The call or the invitation to watch, over the town (docs/specs/
/// tournament.md § 4 and § 6.1), or `null`. It never blocks the input.
Widget? tourneyCallCard(
    BuildContext context, SessionController c, SessionView view) {
  final run = c.runningTourney;
  final s = run?.state;
  final fight = s?.fight;
  if (run == null || s == null || fight == null) return null;
  final (a, b) = s.bracket!.pair(s.bracket!.current!)!;
  final me = s.byPlayer(view.localId);
  final mine = me != null && (me.id == a || me.id == b);
  final names = {'a': tourneyName(s, a), 'b': tourneyName(s, b)};
  if (s.live) {
    if (c.hiddenDuel == fight) return null;
    return _Card(
      key: const ValueKey('tourney-watch-card'),
      test: run.test,
      text: context.t('ui.coliseum.card.live', names),
      buttons: [
        DsButton(
            context.t(mine ? 'ui.coliseum.act.back' : 'ui.coliseum.act.watch'),
            key: const ValueKey('tourney-watch'),
            kind: DsButtonKind.primary,
            tooltip: mine ? null : c.watchBlock,
            onPressed: mine || c.watchBlock == null
                ? () => c.enterArena(fight)
                : null),
        DsButton(context.t('ui.coliseum.act.not_now'),
            key: const ValueKey('tourney-watch-no'),
            onPressed: () => c.hideDuelInvite(fight)),
      ],
    );
  }
  if (!mine || me.out) return null;
  final waiting = [
    for (final id in [a, b])
      if (id != me.id)
        if (s.entrant(id) case final e? when !e.ready) e.name
  ];
  return _Card(
    key: const ValueKey('tourney-call-card'),
    test: run.test,
    text: me.ready
        ? waiting.isEmpty
            ? context.t('ui.coliseum.card.ready')
            : context.t(
                'ui.coliseum.card.waiting', {'names': waiting.join(', ')})
        : context.t('ui.coliseum.card.turn', names),
    timer: s.callLeft == null || !s.callOn || me.ready
        ? null
        : SecondsLeft(
            seconds: s.callLeft!,
            on: s.callOn,
            text: (n) => context.t('ui.coliseum.call_left', {'n': n})),
    buttons: [
      DsButton(
          context.t(me.ready
              ? 'ui.coliseum.act.not_ready'
              : 'ui.coliseum.act.ready'),
          key: const ValueKey('tourney-ready'),
          kind: me.ready ? DsButtonKind.secondary : DsButtonKind.primary,
          onPressed: () => c.tourneyAct(TourneyReadyAction(s.id, !me.ready))),
      DsButton(context.t('ui.coliseum.act.bracket'),
          key: const ValueKey('tourney-open'), onPressed: c.openTourneyStatus),
    ],
  );
}

class _Card extends StatelessWidget {
  const _Card(
      {super.key,
      required this.text,
      required this.buttons,
      this.test = false,
      this.timer});

  final String text;
  final bool test;
  final Widget? timer;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => DsCard(
        padding: EdgeInsets.all(DsSpace.sm),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (test) const TestTag(),
          Text(retroText(text),
              textAlign: TextAlign.center,
              style: DsText.body(DsColors.textTitle)),
          if (timer != null) timer!,
          SizedBox(height: DsSpace.xs),
          Wrap(
              alignment: WrapAlignment.center,
              spacing: DsSpace.sm,
              runSpacing: DsSpace.xs,
              children: [
                // The keyboard stays in the game.
                for (final b in buttons) ExcludeFocus(child: b),
              ]),
        ]),
      );
}

/// Atom: PRUEBA, on every screen of a test tournament (§ 4.2).
class TestTag extends StatelessWidget {
  const TestTag({super.key});

  @override
  Widget build(BuildContext context) => Padding(
        key: const ValueKey('tourney-test-tag'),
        padding: EdgeInsets.only(bottom: DsSpace.xs),
        child: DsBadge(context.t('ui.coliseum.test')),
      );
}

/// What goes over the battle in a duel (§ 9): who plays, the turn limit,
/// giving up or leaving, the time to come back, the introduction and the
/// result.
class DuelOverlay extends StatefulWidget {
  const DuelOverlay(
      {super.key,
      required this.view,
      required this.controller,
      required this.bottom});

  final SessionView view;
  final SessionController controller;

  /// Height of the battle bar.
  final double bottom;

  @override
  State<DuelOverlay> createState() => _DuelOverlayState();
}

class _DuelOverlayState extends State<DuelOverlay> {
  bool _ask = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller, view = widget.view;
    final SessionBattle? b = view.session.battle;
    final m = b?.duel, d = b?.state.duel;
    if (b == null || m == null || d == null) return const SizedBox.shrink();
    final st = b.state;
    final run = c.runningTourney;
    final test = run?.test ?? false;
    final mine = view.duelFighter;
    final fresh = st.currentId == null &&
        d.fighters.values.every((f) => f.turns == 0 && f.actions == 0);
    Widget? center;
    if (b.outcomeShown) {
      final win = st.byId(d.winner ?? '');
      center = _result(
          context,
          win == null
              ? ''
              : [
                  for (final c in st.alliesOf(win))
                    if (!c.isSummon) c.name
                ].join(' · '),
          d,
          run);
    } else if (st.outcome == null && m.paused) {
      center = _Panel(key: const ValueKey('duel-away'), test: test, children: [
        for (final e in m.seats.entries)
          if (e.value.missing) ...[
            Text(
                retroText(context.t('ui.coliseum.duel.away',
                    {'name': st.byId(e.key)?.name ?? ''})),
                textAlign: TextAlign.center,
                style: DsText.title()),
            SecondsLeft(
                seconds: e.value.away.ceil(),
                on: m.clockOn,
                text: (n) => context.t('ui.coliseum.duel.away_left', {'n': n})),
          ],
      ]);
    } else if (st.outcome == null && fresh) {
      // Every fighter of the side (teams, tournament.md § 14).
      Widget side(String f) {
        final team = [
          for (final c in st.byId(f) == null ? const <Combatant>[] : st.alliesOf(st.byId(f)!))
            if (!c.isSummon) c
        ];
        return Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            for (final c in team)
              ClassPortrait(c.classId, size: team.length > 1 ? 48 : 72),
          ]),
          ConstrainedBox(
            constraints:
                BoxConstraints(maxWidth: RetroType.width(context, 200)),
            child: Text(team.map((c) => c.name).join(' · '),
                textAlign: TextAlign.center,
                softWrap: true,
                style: DsText.title(DsColors.textTitle)),
          ),
        ]);
      }
      center = _Panel(key: const ValueKey('duel-intro'), test: test, children: [
        Text(retroText(context.t('ui.coliseum.duel.next')),
            style: DsText.subtitle()),
        SizedBox(height: DsSpace.sm),
        Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: DsSpace.md,
            children: [
              side(DuelMatch.a),
              Text(retroText(context.t('ui.coliseum.duel.vs')), style: DsText.title()),
              side(DuelMatch.b),
            ]),
      ]);
    }
    final cur = st.current?.isPlayer ?? false ? st.currentId : null;
    final turns = [for (final f in d.fighters.values) f.turns]
        .reduce((x, y) => x < y ? x : y);
    final over = st.outcome != null;
    return Stack(children: [
      Positioned(
        right: DsSpace.sm,
        bottom: widget.bottom + DsSpace.sm,
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxWidth: RetroType.width(context, 280)),
          child: DsCard(
            key: const ValueKey('duel-status'),
            padding: EdgeInsets.all(DsSpace.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (test && center == null) const TestTag(),
                if (mine == null)
                  Text(retroText(context.t('ui.coliseum.duel.watching')),
                      style: DsText.subtitle()),
                if (!over && cur != null && !m.paused)
                  Text(
                      retroText(cur == mine
                          ? context.t('ui.coliseum.duel.your_turn')
                          : context.t('ui.coliseum.duel.turn_of',
                              {'name': st.byId(cur)?.name ?? ''})),
                      key: const ValueKey('duel-turn'),
                      textAlign: TextAlign.right,
                      style: DsText.body(
                          cur == mine ? DsColors.selected : null)),
                Text(
                    retroText(context.t('ui.coliseum.duel.turns', {
                      'n': turns.clamp(0, DuelRules.maxTurns),
                      'max': DuelRules.maxTurns
                    })),
                    style: DsText.detail()),
                if (!over) ...[
                  SizedBox(height: DsSpace.xs),
                  if (mine == null)
                    ExcludeFocus(
                      child: DsButton(context.t('ui.coliseum.act.leave_arena'),
                          key: const ValueKey('duel-leave'),
                          size: DsButtonSize.compact,
                          onPressed: c.leaveArena),
                    )
                  else if (_ask) ...[
                    Text(retroText(context.t('ui.coliseum.ask.surrender')),
                        textAlign: TextAlign.right, style: DsText.body()),
                    SizedBox(height: DsSpace.xs),
                    Wrap(spacing: DsSpace.xs, children: [
                      ExcludeFocus(
                        child: DsButton(context.t('ui.coliseum.act.surrender'),
                            key: const ValueKey('duel-surrender-yes'),
                            size: DsButtonSize.compact,
                            accent: DsColors.danger,
                            onPressed: () {
                          setState(() => _ask = false);
                          c.surrenderDuel(m.fight);
                        }),
                      ),
                      ExcludeFocus(
                        child: DsButton(context.t('ui.coliseum.act.keep'),
                            key: const ValueKey('duel-surrender-no'),
                            size: DsButtonSize.compact,
                            onPressed: () => setState(() => _ask = false)),
                      ),
                    ]),
                  ] else
                    ExcludeFocus(
                      child: DsButton(context.t('ui.coliseum.act.surrender'),
                          key: const ValueKey('duel-surrender'),
                          size: DsButtonSize.compact,
                          onPressed: () => setState(() => _ask = true)),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
      if (center != null)
        Positioned.fill(
          bottom: widget.bottom,
          child: IgnorePointer(child: Center(child: center)),
        ),
    ]);
  }

  Widget _result(BuildContext context, String winner, DuelState d,
      ({TournamentState state, bool test})? run) {
    final s = run?.state;
    final b = s?.bracket;
    final now = b?.current;
    final pair = now == null ? null : b!.pair(now);
    final id = pair == null
        ? null
        : d.winner == DuelMatch.a
            ? pair.$1
            : pair.$2;
    // The bracket moves on when the arena closes.
    final after = id == null ? null : b!.result(now!, id);
    final next = after?.current;
    final np = next == null ? null : after!.pair(next);
    return _Panel(
        key: const ValueKey('duel-result'),
        test: run?.test ?? false,
        children: [
          Text(retroText(context.t('ui.coliseum.duel.wins', {'name': winner})),
              textAlign: TextAlign.center,
              style: DsText.display(DsColors.reward)),
          if (d.end case final e?)
            Text(retroText(duelEndText(worldStrings(context), e)),
                textAlign: TextAlign.center, style: DsText.body()),
          if (after != null) ...[
            SizedBox(height: DsSpace.sm),
            Text(
                retroText(np == null
                    ? context.t('ui.coliseum.duel.champion')
                    : context.t('ui.coliseum.duel.then', {
                        'a': tourneyName(s!, np.$1),
                        'b': tourneyName(s, np.$2)
                      })),
                textAlign: TextAlign.center,
                style: DsText.subtitle()),
          ],
        ]);
  }
}

class _Panel extends StatelessWidget {
  const _Panel({super.key, required this.children, this.test = false});
  final List<Widget> children;
  final bool test;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: RetroType.width(context, 560)),
        child: DsCard(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (test) const TestTag(),
            ...children,
          ]),
        ),
      );
}
