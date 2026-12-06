import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../../../../app/theme/panel_frame.dart';
import '../../../../app/theme/retro_text.dart';
import '../../../../app/theme/retro_type.dart';
import '../../../../game_engine/data/classes_catalog.dart';
import '../../../../game_engine/data/duel_npc_catalog.dart';
import '../../../../game_engine/models/session_action.dart';
import '../../../../game_engine/models/tournament.dart';
import '../../../../game_engine/rules/bracket_rules.dart';
import '../../../../game_engine/rules/duel_rules.dart';
import '../../../../game_engine/rules/tournament_rules.dart';
import '../../../../core/i18n/catalog_names.dart';
import '../../../../game_engine/rules/biome_regions.dart' show biomeNpcName;
import '../../domain/tourney_text.dart';
import '../hud/tourney_widgets.dart';
import '../session_controller.dart';
import '../session_view.dart';
import '../world_strings.dart';
import 'life_icon.dart';

enum _Ask { start, leave, cancel }

/// Whether there is something to do: sign up, start or get ready.
bool tourneyBadge(SessionController c, SessionView view) {
  final run = c.runningTourney?.state;
  if (run != null) {
    final (a, b) = run.bracket!.pair(run.bracket!.current!)!;
    final me = run.byPlayer(view.localId);
    return me != null && !me.ready && !me.out && (me.id == a || me.id == b);
  }
  final s = c.town.tournament, p = view.me?.profile;
  if (s == null || p == null || !TournamentRules.isOpen(s)) return false;
  final me = s.byPlayer(view.localId);
  if (me == null) {
    return c.hasDuelKey &&
        DuelRules.canEnter(
            classId: p.classId, level: p.level, ascension: p.ascension);
  }
  return s.phase == TourneyPhase.ready &&
      s.entrants.take(Bracket.size).any((e) => e.id == me.id);
}

/// DIARIO > TORNEO (docs/specs/tournament.md § 9): STATUS, BRACKET and
/// PRIZES as subtabs. The world owner can also open a test one (§ 4.2).
class TourneyView extends StatefulWidget {
  const TourneyView(
      {super.key,
      required this.view,
      required this.controller,
      this.statusOnly = false});

  final SessionView view;
  final SessionController controller;

  /// DIARIO: only the status, no actions; signing up, the bracket and
  /// the prizes are at the Coliseum NPC (decision 11).
  final bool statusOnly;

  @override
  State<TourneyView> createState() => _TourneyViewState();
}

class _TourneyViewState extends State<TourneyView> {
  int _tab = 0;
  bool? _test;
  int _entrant = 0, _prize = 0;
  _Ask? _ask;

  SessionController get c => widget.controller;

  bool get _showTest {
    final t = c.town;
    if (t.tournamentTest == null) return false;
    if (_test case final v?) return v;
    final run = c.runningTourney;
    return run?.test ?? t.tournament?.bracket == null;
  }

  void _do(TourneyAction a) {
    setState(() => _ask = null);
    c.tourneyAct(a);
  }

  @override
  Widget build(BuildContext context) {
    final test = _showTest;
    final s = test ? c.town.tournamentTest : c.town.tournament;
    if (widget.statusOnly) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.t('ui.coliseum.manage_at_npc'),
              key: const ValueKey('tourney-status-hint'),
              style: DsText.detail()),
          SizedBox(height: DsSpace.xs),
          Expanded(child: _status(context, s, test)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: DsSpace.sm,
          children: [
            for (final (i, label) in [
              (0, context.t('ui.coliseum.tab.status')),
              (1, context.t('ui.coliseum.tab.bracket')),
              (2, context.t('ui.coliseum.tab.prizes')),
            ])
              DsButton(label,
                  key: ValueKey('tourney-tab-$i'),
                  size: DsButtonSize.compact,
                  selected: _tab == i,
                  onPressed: () => setState(() => _tab = i)),
            if (c.town.tournamentTest != null)
              DsButton(
                  context.t(test
                      ? 'ui.coliseum.act.see_real'
                      : 'ui.coliseum.act.see_test'),
                  key: const ValueKey('tourney-switch'),
                  size: DsButtonSize.compact,
                  onPressed: () => setState(() {
                        _test = !test;
                        _ask = null;
                        _entrant = 0;
                      })),
            if (test) const TestTag(),
          ],
        ),
        SizedBox(height: DsSpace.xs),
        Expanded(
          child: switch (_tab) {
            0 => _status(context, s, test),
            1 => _bracket(context, s),
            _ => _prizes(context, test),
          },
        ),
      ],
    );
  }

  // ---------------- status ----------------

  String _phase(BuildContext context, TournamentState? s, bool test) {
    final day = c.town.sky.day;
    final wait = TournamentRules.waitDays(c.town);
    switch (s?.phase) {
      case TourneyPhase.signup:
        final left = s!.openDay - day;
        return left > 0
            ? context.t('ui.coliseum.phase.signup', {'n': left})
            : context.t('ui.coliseum.phase.signup_open');
      case TourneyPhase.ready:
        return context.t('ui.coliseum.phase.ready');
      case TourneyPhase.running:
        final f = s!.bracket!.current!;
        final (a, b) = s.bracket!.pair(f)!;
        return context.t('ui.coliseum.phase.running', {
          'n': f + 1,
          'max': Bracket.fights,
          'a': tourneyName(s, a),
          'b': tourneyName(s, b),
        });
      case TourneyPhase.cooldown when test:
        return context.t('ui.coliseum.phase.test_done');
      case _ when wait > 0:
        return context.t('ui.coliseum.phase.wait', {'n': wait});
      default:
        return context.t('ui.coliseum.phase.locked');
    }
  }

  Widget _status(BuildContext context, TournamentState? s, bool test) {
    final list = s?.entrants ?? const <TourneyEntrant>[];
    final sel = list.isEmpty ? null : list[_entrant.clamp(0, list.length - 1)];
    final locked = s == null || (!test && s.phase == TourneyPhase.cooldown);
    final kael = TournamentRules.def();
    return DsGridDetailLayout(
      keyPrefix: 'tourney',
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(retroText(_phase(context, s, test)),
              key: const ValueKey('tourney-phase'),
              softWrap: true,
              style: DsText.subtitle()),
          SizedBox(height: DsSpace.xs),
          if (locked)
            for (final r in TournamentRules.requirements(c.town))
              DsChecklistLine(DsQuestObjective(
                switch (r.kind) {
                  TourneyReqKind.resident => context.t(
                      'ui.coliseum.req.resident',
                      {'name': biomeNpcName(kael?.proposer ?? '')}),
                  TourneyReqKind.friendship =>
                    context.t('ui.coliseum.req.friendship', {
                      'name': biomeNpcName(kael?.proposer ?? ''),
                      'have': r.have,
                      'need': r.need
                    }),
                  TourneyReqKind.renown => context.t('ui.coliseum.req.renown',
                      {'have': r.have, 'need': r.need}),
                },
                done: r.met,
                key: ValueKey('tourney-req-${r.kind.name}'),
              )),
          if (list.isNotEmpty)
            Text(
                retroText(context.t('ui.coliseum.entrants', {
                  'n': list.length.clamp(0, Bracket.size),
                  'max': Bracket.size,
                  'wait': (list.length - Bracket.size).clamp(0, 999),
                })),
                style: DsText.detail()),
          if (s?.callLeft case final left?
              when s!.callOn && s.phase == TourneyPhase.running)
            SecondsLeft(
                seconds: left,
                on: s.callOn,
                text: (n) => context.t('ui.coliseum.call_left', {'n': n})),
        ],
      ),
      count: list.length,
      empty: Text(
          retroText(context.t(
              locked ? 'ui.coliseum.closed_info' : 'ui.coliseum.no_entrants')),
          softWrap: true,
          style: DsText.body(DsColors.textSecondary)),
      cell: (context, i, size) {
        final e = list[i];
        return DsItemCell(
          key: ValueKey('tourney-entrant-${e.id}'),
          dimension: size,
          icon: ClassPortrait(e.classId, size: 32),
          border: i >= Bracket.size ? DsColors.textSecondary : DsColors.border,
          count: i + 1,
          selected: e.id == sel?.id,
          onTap: () => setState(() => _entrant = i),
        );
      },
      detail: DsDetailPane(
        key: const ValueKey('tourney-detail'),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (sel != null) ...[
              Center(child: ClassPortrait(sel.classId, size: 96)),
              Text(sel.name, softWrap: true, style: DsText.title()),
              Text(classNameOf(sel.classId), style: DsText.subtitle()),
              Text(
                  retroText(_entrantState(
                      context, s!, sel, list.indexOf(sel))),
                  softWrap: true,
                  style: DsText.body()),
              SizedBox(height: DsSpace.sm),
            ],
            Text(retroText(context.t('ui.coliseum.how')),
                softWrap: true, style: DsText.description()),
          ],
        ),
        actions: widget.statusOnly ? null : _actions(context, s, test),
      ),
    );
  }

  String _entrantState(
      BuildContext context, TournamentState s, TourneyEntrant e, int i) {
    if (s.phase != TourneyPhase.running &&
        !TournamentRules.teams(s)
            .take(Bracket.size)
            .any((g) => g.any((x) => x.id == e.id))) {
      return context.t('ui.coliseum.state.waiting');
    }
    if (s.phase == TourneyPhase.running) {
      if (!TournamentRules.inPlay(s, e.id)) {
        return context.t('ui.coliseum.state.lost');
      }
      if (e.out) return context.t('ui.coliseum.state.left');
      if (e.ready) return context.t('ui.coliseum.state.ready');
    }
    return context.t(e.playerId == null
        ? 'ui.coliseum.state.absent'
        : 'ui.coliseum.state.in');
  }

  Widget? _actions(BuildContext context, TournamentState? s, bool test) {
    final owner = c.isWorldOwner;
    final p = widget.view.me?.profile;
    final me = s?.byPlayer(widget.view.localId);
    Widget btn(String id, StringKey key, VoidCallback? on,
            {DsButtonKind kind = DsButtonKind.secondary,
            String? why,
            Color? accent}) =>
        DsButton(context.t(key),
            key: ValueKey('tourney-$id'),
            kind: kind,
            accent: accent,
            size: DsButtonSize.compact,
            tooltip: why,
            onPressed: on);
    if (_ask case final ask? when s != null) {
      final absent = [
        for (final g in TournamentRules.teams(s).take(Bracket.size))
          for (final e in g)
            if (e.playerId == null) e.name
      ];
      return Column(
        key: const ValueKey('tourney-ask'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
              retroText(switch (ask) {
                _Ask.start when absent.isEmpty =>
                  context.t('ui.coliseum.ask.start'),
                _Ask.start => context.t('ui.coliseum.ask.start_absent',
                    {'names': absent.join(', ')}),
                _Ask.leave => context.t('ui.coliseum.ask.leave'),
                _Ask.cancel => context.t(test
                    ? 'ui.coliseum.ask.cancel_test'
                    : 'ui.coliseum.ask.cancel'),
              }),
              softWrap: true,
              style: DsText.body()),
          SizedBox(height: DsSpace.xs),
          Wrap(spacing: DsSpace.xs, runSpacing: DsSpace.xs, children: [
            btn(
                'yes',
                'ui.coliseum.act.confirm',
                () => _do(switch (ask) {
                      _Ask.start => TourneyStartAction(s.id),
                      _Ask.leave => TourneyLeaveAction(s.id),
                      _Ask.cancel => TourneyCancelAction(s.id),
                    }),
                kind: DsButtonKind.primary,
                accent: ask == _Ask.start ? null : DsColors.danger),
            btn('no', 'ui.coliseum.act.back_out',
                () => setState(() => _ask = null)),
          ]),
        ],
      );
    }
    final out = <Widget>[];
    if (s != null && s.phase != TourneyPhase.cooldown) {
      final open = TournamentRules.isOpen(s);
      if (open && me == null && p != null) {
        final can = test ||
            DuelRules.canEnter(
                classId: p.classId,
                level: p.level,
                ascension: p.ascension);
        final why = !c.hasDuelKey
            ? context.t('ui.coliseum.why.no_key')
            : !can
                ? context
                    .t('ui.coliseum.why.level', {'n': DuelRules.minLevel})
                : null;
        if (s.free) {
          // Free sides (§ 14): pick a side.
          for (final b in const [false, true]) {
            final n = TournamentRules.freeSide(s, b).length;
            final max = b ? s.sizeB : s.size;
            out.add(DsButton(
                context.t(b ? 'ui.coliseum.side.b' : 'ui.coliseum.side.a',
                    {'n': n, 'max': max}),
                key: ValueKey('tourney-side-${b ? 'b' : 'a'}'),
                size: DsButtonSize.compact,
                kind: DsButtonKind.primary,
                tooltip: why,
                onPressed: why == null && n < max
                    ? () => _do(TourneySignupAction(s.id,
                        team: b ? TourneyEntrant.sideB : null))
                    : null));
          }
        } else {
          out.add(btn('signup', 'ui.coliseum.act.signup',
              why == null ? () => _do(TourneySignupAction(s.id)) : null,
              kind: DsButtonKind.primary, why: why));
        }
        // Teams (tournament.md § 14): join a captain with room.
        if (s.size > 1 && !s.free) {
          for (final cap in s.entrants) {
            if (cap.team.isNotEmpty || s.team(cap.id).length >= s.size) {
              continue;
            }
            out.add(DsButton(
                context.t('ui.coliseum.act.join', {'name': cap.name}),
                key: ValueKey('tourney-join-${cap.id}'),
                size: DsButtonSize.compact,
                tooltip: why,
                onPressed: why == null
                    ? () => _do(TourneySignupAction(s.id, team: cap.id))
                    : null));
          }
        }
      }
      // The owner picks 1v1 / 2v2 / 3v3 while sign-up is open.
      if (owner && open) {
        for (var n = 1; n <= TournamentState.maxSize; n++) {
          out.add(DsButton(context.t('ui.coliseum.format.n', {'n': n}),
              key: ValueKey('tourney-format-$n'),
              size: DsButtonSize.compact,
              kind: n == s.size && !s.free
                  ? DsButtonKind.primary
                  : DsButtonKind.secondary,
              onPressed: n == s.size && !s.free
                  ? null
                  : () => _do(TourneyFormatAction(s.id, n))));
        }
        // Free sides: one fight, test only (§ 14).
        if (test) {
          for (final (a, b) in const [(1, 2), (1, 3), (2, 3)]) {
            final on = s.free && s.size == a && s.sizeB == b;
            out.add(DsButton(
                context.t('ui.coliseum.format.free', {'a': a, 'b': b}),
                key: ValueKey('tourney-free-$a-$b'),
                size: DsButtonSize.compact,
                kind: on ? DsButtonKind.primary : DsButtonKind.secondary,
                onPressed: on
                    ? null
                    : () => _do(TourneyFormatAction(s.id, a, sizeB: b))));
          }
        }
      }
      if (s.phase == TourneyPhase.ready &&
          me != null &&
          (s.free ||
              TournamentRules.teams(s)
                  .take(Bracket.size)
                  .any((g) => g.any((e) => e.id == me.id)))) {
        final other = c.runningTourney != null;
        out.add(btn('start', 'ui.coliseum.act.start',
            other ? null : () => setState(() => _ask = _Ask.start),
            kind: DsButtonKind.primary,
            why: other ? context.t('ui.coliseum.why.other') : null));
      }
      if (s.phase == TourneyPhase.running) {
        if (s.live) {
          final why = c.watchBlock;
          out.add(btn('go', 'ui.coliseum.act.watch',
              why == null ? () => c.enterArena(s.fight!) : null,
              kind: DsButtonKind.primary, why: why));
        } else if (me != null &&
            !me.out &&
            TournamentRules.inPlay(s, me.id)) {
          out.add(btn(
              'ready-now',
              me.ready
                  ? 'ui.coliseum.act.not_ready'
                  : 'ui.coliseum.act.ready',
              () => c.tourneyAct(TourneyReadyAction(s.id, !me.ready)),
              kind: DsButtonKind.primary));
        }
      }
      if (me != null && open) {
        out.add(btn('leave', 'ui.coliseum.act.leave',
            () => _do(TourneyLeaveAction(s.id))));
      } else if (me != null && !me.out && TournamentRules.inPlay(s, me.id)) {
        out.add(btn('leave', 'ui.coliseum.act.leave',
            () => setState(() => _ask = _Ask.leave)));
      }
      if (owner) {
        out.add(btn('cancel', 'ui.coliseum.act.cancel',
            () => setState(() => _ask = _Ask.cancel)));
      }
    }
    final t = c.town.tournamentTest;
    if (owner && (t == null || t.phase == TourneyPhase.cooldown)) {
      out.add(btn('test', 'ui.coliseum.act.test', () {
        setState(() => _test = true);
        _do(const TourneyTestAction());
      }));
    }
    return out.isEmpty
        ? null
        : Wrap(spacing: DsSpace.xs, runSpacing: DsSpace.xs, children: out);
  }

  // ---------------- bracket ----------------

  Widget _bracket(BuildContext context, TournamentState? s) {
    final b = s?.bracket;
    if (s == null || b == null) {
      return Center(
          child: Text(retroText(context.t('ui.coliseum.no_bracket')),
              textAlign: TextAlign.center, style: DsText.body()));
    }
    final mine = s.byPlayer(widget.view.localId);
    final me = mine == null ? null : s.placeOf(mine);
    final size = RetroType.width(context, 30);
    DsBracketSlot slot(int fight, int side) {
      final key = ValueKey('tourney-slot-$fight-$side');
      final id = b.sideOf(fight, side);
      if (id == null) return DsBracketSlot(key: key);
      final npc = duelNpc(id) != null;
      final won = fight < b.winners.length ? b.winners[fight] : null;
      return DsBracketSlot(
        key: key,
        title: tourneyName(s, id),
        subtitle: [
          classNameOf(tourneyClass(s, id)),
          if (npc) context.t('ui.coliseum.npc_tag'),
          if (fight == b.current)
            context.t(s.live ? 'ui.coliseum.live' : 'ui.coliseum.now'),
        ].join(' · '),
        portrait: ClassPortrait(tourneyClass(s, id), size: size),
        tag: id == me ? context.t('ui.coliseum.you') : null,
        mark: won != null && won != id
            ? DsBracketMark.out
            : fight == b.current
                ? DsBracketMark.current
                : DsBracketMark.normal,
        // The live fight: click to go and watch (tournament.md § 6.1).
        onTap: fight == b.current && s.live && c.watchBlock == null
            ? () => c.enterArena(s.fight!)
            : null,
      );
    }

    final top = b.champion;
    final line =
        top == null ? null : duelNpcLine(worldStrings(context), top);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: DsBracket(
            key: const ValueKey('tourney-bracket'),
            titles: [
              context.t('ui.coliseum.round.first'),
              context.t('ui.coliseum.round.semi'),
              context.t('ui.coliseum.round.final'),
              context.t('ui.coliseum.round.champion'),
            ],
            rounds: [
              for (final fights in const [
                [0, 1, 2, 3],
                [4, 5],
                [6]
              ])
                [
                  for (final f in fights)
                    for (final side in const [0, 1]) slot(f, side)
                ],
              [
                top == null
                    ? const DsBracketSlot(key: ValueKey('tourney-champion'))
                    : DsBracketSlot(
                        key: const ValueKey('tourney-champion'),
                        title: tourneyName(s, top),
                        subtitle: [
                          classNameOf(tourneyClass(s, top)),
                          if (duelNpc(top) != null)
                            context.t('ui.coliseum.npc_tag'),
                        ].join(' · '),
                        portrait:
                            ClassPortrait(tourneyClass(s, top), size: size),
                        tag: top == me ? context.t('ui.coliseum.you') : null,
                        mark: DsBracketMark.champion,
                      )
              ],
            ],
          ),
        ),
        if (line != null)
          Text(
              context.t('ui.coliseum.says',
                  {'name': tourneyName(s, top!), 'line': line}),
              softWrap: true, style: DsText.description()),
      ],
    );
  }

  // ---------------- prizes ----------------

  Widget _prizes(BuildContext context, bool test) {
    final champion = widget.view.me?.profile.champion ?? false;
    final list = [
      (
        id: 'entry',
        gold: TournamentRules.goldEntry as int?,
        name: context.t('ui.coliseum.prize.entry'),
        info: context.t('ui.coliseum.prize.entry_info'),
      ),
      (
        id: 'win',
        gold: TournamentRules.goldWin as int?,
        name: context.t('ui.coliseum.prize.win'),
        info: context.t('ui.coliseum.prize.win_info'),
      ),
      (
        id: 'champion',
        gold: TournamentRules.goldChampion as int?,
        name: context.t('ui.coliseum.prize.champion'),
        info: context.t('ui.coliseum.prize.champion_info'),
      ),
      (
        id: 'trophy',
        gold: null,
        name: context.t('ui.coliseum.prize.trophy'),
        info: context.t('ui.coliseum.prize.trophy_info'),
      ),
    ];
    final sel = list[_prize.clamp(0, list.length - 1)];
    Widget icon(int? gold, double size) => gold == null
        ? LifeIcon('home_champion_trophy', LifeIconKind.herramienta,
            size: size)
        : SizedBox.square(
            dimension: size,
            child: FittedBox(child: DsGold(gold, iconSize: 20)));
    return DsGridDetailLayout(
      keyPrefix: 'tourney-prize',
      header: test
          ? Text(retroText(context.t('ui.coliseum.prize.none_test')),
              softWrap: true, style: DsText.subtitle())
          : null,
      count: list.length,
      cell: (context, i, size) => DsItemCell(
        key: ValueKey('tourney-prize-${list[i].id}'),
        dimension: size,
        icon: icon(list[i].gold, 32),
        border: DsColors.reward,
        selected: list[i].id == sel.id,
        onTap: () => setState(() => _prize = i),
      ),
      detail: DsDetailPane(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(child: icon(sel.gold, 96)),
            SizedBox(height: DsSpace.sm),
            Text(retroText(sel.name), softWrap: true, style: DsText.title()),
            if (sel.gold case final g?) DsGold(g),
            Text(retroText(sel.info), softWrap: true, style: DsText.body()),
            if (sel.gold == null)
              DsChecklistLine(DsQuestObjective(
                  context.t(champion
                      ? 'ui.coliseum.prize.owned'
                      : 'ui.coliseum.prize.not_owned'),
                  done: champion)),
          ],
        ),
      ),
    );
  }

  static String classNameOf(String? id) =>
      id == null ? '' : kClasses[id]?.tr ?? id;
}

/// The Coliseum at its NPC (ux_journey.md § 4, decision 11): sign up,
/// bracket and prizes, the full [TourneyView] in its own frame.
class TourneyPanel extends StatelessWidget {
  const TourneyPanel({super.key, required this.view, required this.controller});

  final SessionView view;
  final SessionController controller;

  @override
  Widget build(BuildContext context) => PanelFrame(
        key: const ValueKey('panel-tourney'),
        title: context.t('ui.coliseum.tab.title'),
        width: 960,
        onClose: controller.closePanel,
        actions: [
          PanelButton(context.t('ui.town.journal.close'),
              key: const ValueKey('tourney-close'),
              onPressed: controller.closePanel),
        ],
        child: SizedBox(
          height: 480,
          child: TourneyView(
              key: const ValueKey('tourney-manage-view'),
              view: view,
              controller: controller),
        ),
      );
}
