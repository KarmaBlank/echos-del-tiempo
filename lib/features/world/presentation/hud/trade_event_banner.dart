import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../../../../game_engine/models/trade_events.dart';
import '../session_controller.dart';
import '../world_strings.dart';

/// The big announcement of a new trade event for the whole party
/// (trade_events.md § 17): the shared [DsAnnounceBanner] with the event's
/// icon, what it is and a MARK ON MAP button when the event has a spot on
/// the overworld. Every peer sees it: it reads the replicated town state.
class TradeEventBanner extends StatefulWidget {
  const TradeEventBanner({super.key, required this.controller});

  final SessionController controller;

  /// How long the banner stays up.
  static const shown = Duration(seconds: 8);

  /// Events with a spot on the overworld map.
  static bool markable(TradeEventKind k) =>
      k == TradeEventKind.legend ||
      k == TradeEventKind.shoal ||
      k == TradeEventKind.vein ||
      k == TradeEventKind.collapse;

  @override
  State<TradeEventBanner> createState() => _TradeEventBannerState();
}

class _TradeEventBannerState extends State<TradeEventBanner> {
  final List<TradeEvent> _queue = [];
  Timer? _timer;

  static String _key(TradeEvent e) => '${e.day}:${e.kind.name}';

  void _collect() {
    final c = widget.controller;
    for (final e in c.town.trade.active) {
      if (c.tradeAnnounced.add(_key(e))) _queue.add(e);
    }
    if (_queue.isNotEmpty && _timer == null) {
      _timer = Timer(TradeEventBanner.shown, _next);
    }
  }

  void _next() {
    if (!mounted) return;
    setState(() {
      if (_queue.isNotEmpty) _queue.removeAt(0);
      _timer = null;
      if (_queue.isNotEmpty) _timer = Timer(TradeEventBanner.shown, _next);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _collect();
    if (_queue.isEmpty) return const SizedBox.shrink();
    final e = _queue.first;
    final c = widget.controller;
    final icon = switch (e.kind) {
      TradeEventKind.legend => DsIcon.tradeLegend,
      TradeEventKind.vein => DsIcon.tradeVein,
      _ => DsIcon.tradeEvent,
    };
    final marked = c.tradeMarked.contains(e.kind);
    return DsAnnounceBanner(
      key: ValueKey('tev-banner-${e.kind.name}'),
      title: context.t('ui.town.tev.kind.${e.kind.name}'),
      color: DsColors.textKey,
      leading: DsUiIcon(icon, size: DsSizes.itemIcon),
      body: context.t('ui.town.tev.desc.${e.kind.name}'),
      actions: [
        if (TradeEventBanner.markable(e.kind))
          DsButton(
              context.t(marked ? 'ui.town.tev.marked' : 'ui.town.tev.mark'),
              key: const ValueKey('tev-banner-mark'),
              kind: DsButtonKind.primary,
              onPressed: marked
                  ? null
                  : () => setState(() => c.markTradeEvent(e))),
        DsButton(context.t('ui.town.tev.dismiss'),
            key: const ValueKey('tev-banner-close'), onPressed: () {
          _timer?.cancel();
          _timer = null;
          _next();
        }),
      ],
    );
  }
}
