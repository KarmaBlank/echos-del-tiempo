import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../../../../app/theme/proto_colors.dart';

import '../../../../app/theme/proto_markup.dart';
import '../../../../app/theme/retro_panel.dart';
import '../../../../app/theme/retro_theme.dart';
import '../../../../game_engine/models/session_action.dart';
import '../session_view.dart';
import '../world_strings.dart';

/// Línea de sistema que merece aviso con el chat plegado (v0.8.1): las
/// que empiezan con `¡` (misión aceptada, piso despejado, subida de
/// nivel, Eco completado…), las de misión opcional, las propuestas que
/// piden votar y las convocatorias (free_movement.md § 2.1). Ver docs/specs/exploration.md § "Chat".
bool isImportantChat(ChatLine l) =>
    l.system &&
    (l.text.startsWith('¡') ||
        l.text.startsWith('Misión opcional') ||
        l.text.endsWith('¡Voten!') ||
        l.text.endsWith('— UNIRSE para ir juntos.'));

/// Chat (`#chatbox` del prototipo, líneas 103-106 y 1376-1379): las
/// últimas 5 líneas (`#chatlog` en `#c8d2ff`; sistema `.sys` en verde
/// con `» `, jugadores con su nombre en negrita dorada) y el campo
/// `Enter para chatear…` de 120 caracteres.
///
/// Enter en el campo manda el mensaje y devuelve el foco al juego; Esc lo
/// devuelve sin mandar (líneas 909-912). Con [collapsible] (ajuste CHAT:
/// OCULTO, v0.8.1) el chat se ve plegado en la píldora `CHAT [ENTER]`
/// con el contador `+N` de mensajes nuevos y solo se despliega mientras
/// el campo tiene el foco. Ver docs/specs/exploration.md § "Chat".
class ChatBox extends StatefulWidget {
  const ChatBox({
    super.key,
    required this.lines,
    required this.focusNode,
    required this.onSend,
    required this.onDone,
    this.collapsible = false,
    this.notices = true,
    this.localName,
    this.noticeDuration = toastDuration,
    this.dismissSignal,
    this.band = false,
    this.bandLines = 2,
  });

  /// In the bottom band of the world frame (ui_reform.md § 4.2): the
  /// last [bandLines] lines, one line each, and the field only while
  /// writing (it takes the place of the oldest line). No toasts.
  final bool band;
  final int bandLines;

  final List<ChatLine> lines;

  /// Foco del campo; `WorldScreen` lo enfoca con Enter.
  final FocusNode focusNode;
  final ValueChanged<String> onSend;

  /// Se terminó de escribir (Enter o Esc): el foco vuelve al juego.
  final VoidCallback onDone;

  /// Plegado salvo mientras se escribe (CHAT: OCULTO).
  final bool collapsible;

  /// Plegado: avisos de 4 s de las líneas de sistema importantes.
  final bool notices;

  /// Nombre (con título) del jugador local: sus mensajes no suman al
  /// contador.
  final String? localName;

  /// Cuánto dura cada aviso (DURACIÓN DE LOS AVISOS, accessibility.md
  /// § 9.5); `null` = hasta cerrarlo (su × o `Retroceso`).
  final Duration? noticeDuration;

  /// "Cerrar todos los avisos" (`noticeDismissProvider`).
  final Listenable? dismissSignal;

  static const visibleLines = 5;
  static const toastDuration = Duration(seconds: 4);
  static const maxToasts = 3;

  @override
  State<ChatBox> createState() => _ChatBoxState();
}

class _Toast {
  _Toast(this.line, this.timer);
  final ChatLine line;

  /// `null`: hasta cerrarlo.
  final Timer? timer;
}

class _ChatBoxState extends State<ChatBox> {
  final _text = TextEditingController();

  /// Última línea ya contada (por identidad: la lista tiene tope).
  ChatLine? _seen;
  int _unread = 0;
  final _toasts = <_Toast>[];

  bool get _open => !widget.collapsible || widget.focusNode.hasFocus;

  @override
  void initState() {
    super.initState();
    widget.focusNode.onKeyEvent = _onKey;
    widget.focusNode.addListener(_onFocus);
    widget.dismissSignal?.addListener(_dismissAll);
    _seen = widget.lines.isEmpty ? null : widget.lines.last;
  }

  void _dismissAll() {
    if (!mounted || _toasts.isEmpty) return;
    setState(_clearToasts);
  }

  void _dismiss(_Toast t) {
    t.timer?.cancel();
    setState(() => _toasts.remove(t));
  }

  @override
  void didUpdateWidget(ChatBox old) {
    super.didUpdateWidget(old);
    if (old.focusNode != widget.focusNode) {
      old.focusNode.removeListener(_onFocus);
      widget.focusNode.onKeyEvent = _onKey;
      widget.focusNode.addListener(_onFocus);
    }
    if (old.dismissSignal != widget.dismissSignal) {
      old.dismissSignal?.removeListener(_dismissAll);
      widget.dismissSignal?.addListener(_dismissAll);
    }
    if (!widget.collapsible || !widget.notices) _clearToasts();
    _absorb(widget.lines);
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocus);
    widget.dismissSignal?.removeListener(_dismissAll);
    _clearToasts();
    _text.dispose();
    super.dispose();
  }

  void _onFocus() {
    if (!mounted) return;
    setState(() {
      if (widget.focusNode.hasFocus) {
        _unread = 0;
        _clearToasts();
      }
      _seen = widget.lines.isEmpty ? null : widget.lines.last;
    });
  }

  void _clearToasts() {
    for (final t in _toasts) {
      t.timer?.cancel();
    }
    _toasts.clear();
  }

  /// Cuenta lo nuevo desde [_seen] (plegado): mensajes de otros al
  /// contador y líneas de sistema importantes a los avisos.
  void _absorb(List<ChatLine> lines) {
    if (lines.isEmpty || identical(lines.last, _seen)) return;
    if (_open) {
      _seen = lines.last;
      return;
    }
    final at =
        _seen == null ? -1 : lines.lastIndexWhere((l) => identical(l, _seen));
    for (final l in lines.sublist(at + 1)) {
      if (!l.system) {
        if (l.from != widget.localName) _unread++;
      } else if (widget.notices && isImportantChat(l)) {
        _addToast(l);
      }
    }
    _seen = lines.last;
  }

  void _addToast(ChatLine l) {
    late final _Toast toast;
    final d = widget.noticeDuration;
    toast = _Toast(
        l,
        d == null
            ? null
            : Timer(d, () {
                if (mounted) setState(() => _toasts.remove(toast));
              }));
    _toasts.add(toast);
    while (_toasts.length > ChatBox.maxToasts) {
      _toasts.removeAt(0).timer?.cancel();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.escape) {
      _text.clear();
      widget.onDone();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _submit(String value) {
    final v = value.trim();
    if (v.isNotEmpty) widget.onSend(v);
    _text.clear();
    widget.onDone();
  }

  static String _markup(ChatLine l) => l.system
      ? '<span class="sys">» ${protoEsc(l.text)}</span>'
      : '<b>${protoEsc(l.from ?? '')}:</b> ${protoEsc(l.text)}';

  /// The unread counter of the pill (null with nothing new).
  Widget? _unreadBadge() => _unread > 0
      ? DsBadge('+$_unread', key: const ValueKey('chat-unread'))
      : null;

  /// The chat of the bottom band ([ChatBox.band]).
  Widget _band(BuildContext context, Widget field) {
    // SIEMPRE VISIBLE: the field stays on screen.
    final focused = widget.focusNode.hasFocus || !widget.collapsible;
    final n = focused ? widget.bandLines - 1 : widget.bandLines;
    final lines = widget.lines;
    final shown = lines.length > n ? lines.sublist(lines.length - n) : lines;
    final lineStyle = TextStyle(color: ProtoColors.chat, height: RetroType.lineTight);
    // Always there (offstage): Enter on the map focuses it.
    final hidden = Offstage(
        key: const ValueKey('chat-panel'), offstage: !focused, child: field);
    if (!_open) {
      return Stack(key: const ValueKey('chat-band'), children: [
        hidden,
        Positioned.fill(
          child: Align(
            alignment: Alignment.bottomLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: ExcludeFocus(
                child: DsButton(
                  context.t('ui.world.chat.open'),
                  key: const ValueKey('chat-pill'),
                  size: DsButtonSize.compact,
                  onPressed: widget.focusNode.requestFocus,
                  trailing: _unreadBadge(),
                ),
              ),
            ),
          ),
        ),
      ]);
    }
    // The newest lines at the bottom; what does not fit is cut at the top.
    return ClipRect(
      key: const ValueKey('chat-band'),
      child: OverflowBox(
        alignment: Alignment.bottomLeft,
        maxHeight: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final l in shown)
              ProtoText(_markup(l),
                  style: lineStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            hidden,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lines = widget.lines;
    final last = lines.length > ChatBox.visibleLines
        ? lines.sublist(lines.length - ChatBox.visibleLines)
        : lines;
    final lineStyle =
        TextStyle(color: ProtoColors.chat, height: RetroType.line);
    final Widget field = TextField(
      key: const ValueKey('chat-input'),
      controller: _text,
      focusNode: widget.focusNode,
      maxLength: ChatAction.maxLength,
      maxLengthEnforcement: MaxLengthEnforcement.enforced,
      textInputAction: TextInputAction.send,
      onSubmitted: _submit,
      style: TextStyle(
          fontFamily: RetroType.bodyFamily,
          letterSpacing: RetroType.letterSpacing,
          fontFamilyFallback: RetroType.bodyFallback,
          fontSize: RetroType.small,
          color: ProtoColors.white),
      cursorColor: ProtoColors.gold,
      decoration: InputDecoration(
        isDense: true,
        counterText: '',
        hintText: context.t('ui.world.chat.hint'),
        hintStyle: TextStyle(
            fontFamily: RetroType.bodyFamily,
            letterSpacing: RetroType.letterSpacing,
            fontFamilyFallback: RetroType.bodyFallback,
            fontSize: RetroType.small,
            color: ProtoColors.dim),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      ),
    );
    if (widget.band) return _band(context, field);
    final panel = RetroPanel(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Never truncated; a tall log shows its newest lines.
          ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.4),
            child: SingleChildScrollView(
              key: const ValueKey('chat-log'),
              reverse: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final l in last)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: ProtoText(_markup(l), style: lineStyle),
                    ),
                ],
              ),
            ),
          ),
          // Sin alto fijo: el campo crece con el tamaño del texto.
          field,
        ],
      ),
    );
    if (!widget.collapsible) return panel;
    final open = _open;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!open) ...[
          for (final (i, t) in _toasts.indexed)
            Padding(
              key: ValueKey('chat-toast-$i'),
              padding: const EdgeInsets.only(bottom: 4),
              // Aviso del sistema (design_system.md § 6), entero.
              child: DsToast(
                '',
                content: ProtoText(_markup(t.line), style: lineStyle),
                closeKey: ValueKey('chat-toast-close-$i'),
                closeFocusable: false,
                onClose: t.timer == null ? () => _dismiss(t) : null,
              ),
            ),
          // La píldora no toma el foco: el teclado sigue en el juego.
          ExcludeFocus(
            child: DsButton(
              context.t('ui.world.chat.open'),
              key: const ValueKey('chat-pill'),
              size: DsButtonSize.compact,
              onPressed: widget.focusNode.requestFocus,
              trailing: _unreadBadge(),
            ),

          ),
        ],
        // El campo existe siempre (fuera de escena plegado): Enter en el
        // mapa lo enfoca y eso lo despliega.
        Offstage(
          key: const ValueKey('chat-panel'),
          offstage: !open,
          child: panel,
        ),
      ],
    );
  }
}
