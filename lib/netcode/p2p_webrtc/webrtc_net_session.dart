import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../game_engine/data/game_catalog.dart';
import '../contracts/net_session.dart';
import '../protocol/protocol_net_session.dart';
import 'signaling_service.dart';

/// [NetSession] P2P por internet: un `RTCDataChannel` por cliente
/// (estrella alrededor del host, hasta 3 clientes) y Firestore solo para
/// la señalización ([SignalingService]: SDK en web/móvil, REST en
/// escritorio). El protocolo del juego
/// es el de [ProtocolNetSession]; este archivo es el único del proyecto
/// que sabe que existe WebRTC. Ver docs/specs/netcode.md § "P2P".
class WebRTCNetSession extends ProtocolNetSession {
  WebRTCNetSession({
    required SignalingService signaling,
    super.catalog = GameCatalog.standard,
    super.maxPlayers,
    super.game,
    math.Random? random,
    this.lossyLane = false,
  })  : _signaling = signaling,
        _random = random ?? math.Random();

  final SignalingService _signaling;
  final math.Random _random;

  /// When joining, also open the lossy channel ([lossyLabel]). Off for
  /// the RPG, whose hosts don't know that channel.
  final bool lossyLane;

  static const _config = <String, dynamic>{
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
    ],
  };

  /// Alfabeto de `randCode` (sin 0/O, 1/I).
  static const codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  /// Tiempo máximo para que el cliente abra el canal.
  static const joinTimeout = Duration(seconds: 20);

  /// Host: una conexión que no abrió su canal en este tiempo se descarta
  /// (el cliente ya se rindió a los [joinTimeout]); así no ocupa un lugar
  /// de [maxPeerConnections] ni sigue consultando la señalización.
  static const hostLinkTimeout = Duration(seconds: 30);

  /// Conexiones a medio armar que el host acepta a la vez (las de más se
  /// ignoran; el protocolo igual rechaza al quinto jugador).
  static const maxPeerConnections = 6;

  /// Label of the second, lossy channel (unordered, no retransmits) a
  /// client opens when [lossyLane] is on; the host takes it as that
  /// link's lossy lane.
  static const lossyLabel = 'fast';

  String? _code;
  bool _host = false;
  String? _clientPeerId;
  final _rtcLinks = <_RtcLink>{};
  final _subs = <StreamSubscription<Object?>>[];

  String _randomCode() => List.generate(
      5, (_) => codeAlphabet[_random.nextInt(codeAlphabet.length)]).join();

  // ------------------------------------------------------------------
  // Host
  // ------------------------------------------------------------------

  @override
  Future<String> openRoom(void Function(PeerLink link) onPeer) async {
    _host = true;
    String? code;
    try {
      for (var i = 0; i < 8 && code == null; i++) {
        final c = _randomCode();
        // `unavailable-id` del prototipo: si el código existe, otro.
        if (await _signaling.createRoom(c)) code = c;
      }
    } on SignalingException catch (e) {
      throw NetException('No se pudo crear la sala: ${e.message}',
          key: 'ui.lobby.net.create_failed', args: {'error': e.message});
    } on Object catch (e) {
      throw NetException(
          'Error de red al crear la sala ($e). '
          '¿Tienes internet? Prueba de nuevo.',
          key: 'ui.lobby.net.create_net_error',
          args: {'error': '$e'});
    }
    if (code == null) {
      throw const NetException('No se pudo crear la sala. Prueba de nuevo.',
          key: 'ui.lobby.net.create_retry');
    }
    final room = code;
    _code = room;
    _subs.add(_signaling.watchOffers(room).listen(
          (offer) => unawaited(_accept(room, offer, onPeer)),
          onError: (Object _) =>
              transportLost('Se perdió la conexión con el servidor de salas.'),
        ));
    return room;
  }

  Future<void> _accept(
      String code, PeerOffer offer, void Function(PeerLink) onPeer) async {
    if (_rtcLinks.length >= maxPeerConnections) return;
    _RtcLink? built;
    try {
      final pc = await createPeerConnection(_config);
      final link = built = _RtcLink(pc, onClosed: (l) => _rtcLinks.remove(l));
      _rtcLinks.add(link);
      final ice = _IceQueue(pc);
      pc.onIceCandidate = (c) {
        if (c.candidate == null) return;
        unawaited(_signaling
            .addCandidate(code, offer.peerId,
                fromHost: true,
                candidate: Map<String, dynamic>.from(c.toMap() as Map))
            .catchError((Object _) {}));
      };
      // El cliente crea el canal (es quien ofrece): llega acá. El host
      // no escribe hasta recibir el `hello`, así que no hace falta
      // esperar a que esté abierto. Abierto, la señalización de este
      // cliente ya no hace falta (deja de escuchar candidatos; en REST,
      // de consultar).
      pc.onDataChannel = (channel) {
        if (channel.label == lossyLabel) {
          link.attachLossy(channel);
          return;
        }
        link.attach(channel, onOpen: link.stopSignaling);
        onPeer(link);
      };
      link.expireUnlessOpen(hostLinkTimeout);
      await pc
          .setRemoteDescription(RTCSessionDescription(offer.sdp, offer.type));
      ice.remoteReady();
      final answer = await pc.createAnswer();
      await pc.setLocalDescription(answer);
      await _signaling.publishAnswer(
          code, offer.peerId, answer.sdp ?? '', answer.type ?? 'answer');
      link.addSubscription(_signaling
          .watchCandidates(code, offer.peerId, fromHost: false)
          .listen(ice.add, onError: (Object _) {}));
    } on Object {
      // Una oferta rota no tumba la sala, pero su conexión a medio armar
      // no se queda ocupando lugar.
      await built?.close();
    }
  }

  // ------------------------------------------------------------------
  // Cliente
  // ------------------------------------------------------------------

  @override
  Future<PeerLink> joinRoom(String code) async {
    final c = code.trim().toUpperCase();
    if (c.length < 4) {
      throw const NetException('Escribe el código de la sala.',
          key: 'ui.lobby.net.enter_code');
    }
    _code = c;
    try {
      if (!await _signaling.roomExists(c)) {
        throw NetException(
            'Sala $c no encontrada. ¿El host sigue con el juego abierto?',
            key: 'ui.lobby.net.room_not_found_open',
            args: {'room': c});
      }
    } on NetException {
      rethrow;
    } on SignalingException catch (e) {
      throw NetException(e.message);
    } on Object catch (e) {
      throw NetException('Error de red: $e',
          key: 'ui.lobby.net.net_error', args: {'error': '$e'});
    }

    final pc = await createPeerConnection(_config);
    final link = _RtcLink(pc, onClosed: (l) => _rtcLinks.remove(l));
    _rtcLinks.add(link);
    final ice = _IceQueue(pc);
    final pendingLocal = <Map<String, dynamic>>[];
    String? peerId;
    pc.onIceCandidate = (cand) {
      if (cand.candidate == null) return;
      final m = Map<String, dynamic>.from(cand.toMap() as Map);
      final id = peerId;
      if (id == null) {
        pendingLocal.add(m); // todavía no existe el documento
      } else {
        unawaited(_signaling
            .addCandidate(c, id, fromHost: false, candidate: m)
            .catchError((Object _) {}));
      }
    };
    final channel = await pc.createDataChannel(
        'game', RTCDataChannelInit()..ordered = true);
    if (lossyLane) {
      link.attachLossy(await pc.createDataChannel(
          lossyLabel,
          RTCDataChannelInit()
            ..ordered = false
            ..maxRetransmits = 0));
    }
    final opened = Completer<void>();
    link.attach(channel, onOpen: () {
      link.stopSignaling();
      if (!opened.isCompleted) opened.complete();
    });

    try {
      final offer = await pc.createOffer();
      await pc.setLocalDescription(offer);
      final id = await _signaling.createPeer(
          c, offer.sdp ?? '', offer.type ?? 'offer');
      peerId = id;
      _clientPeerId = id;
      for (final m in pendingLocal) {
        unawaited(_signaling
            .addCandidate(c, id, fromHost: false, candidate: m)
            .catchError((Object _) {}));
      }
      pendingLocal.clear();
      link.addSubscription(_signaling.watchAnswer(c, id).listen((a) async {
        if (ice.ready) return;
        await pc.setRemoteDescription(RTCSessionDescription(a.sdp, a.type));
        ice.remoteReady();
      }, onError: (Object _) {}));
      link.addSubscription(_signaling
          .watchCandidates(c, id, fromHost: true)
          .listen(ice.add, onError: (Object _) {}));

      await opened.future.timeout(joinTimeout);
    } on SignalingException catch (e) {
      await link.close();
      await _cleanupClientDoc();
      throw NetException('No se pudo conectar a la sala $c: ${e.message}',
          key: 'ui.lobby.net.connect_failed',
          args: {'room': c, 'error': e.message});
    } on Object {
      await link.close();
      await _cleanupClientDoc();
      throw NetException(
          'No se pudo conectar a la sala $c (tiempo agotado). '
          'Puede ser la red (NAT estricta) o que el host ya no esté.',
          key: 'ui.lobby.net.p2p_timeout',
          args: {'room': c});
    }
    // Conectados: la señalización ya no hace falta.
    Timer(const Duration(seconds: 5), () => unawaited(_cleanupClientDoc()));
    return link;
  }

  Future<void> _cleanupClientDoc() async {
    final code = _code, id = _clientPeerId;
    _clientPeerId = null;
    if (code == null || id == null) return;
    try {
      await _signaling.deletePeer(code, id);
    } on Object {
      // la sala ya no existe o no hay red: lo limpia el TTL
    }
  }

  // ------------------------------------------------------------------
  // Cierre
  // ------------------------------------------------------------------

  @override
  Future<void> closeTransport() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
    for (final l in [..._rtcLinks]) {
      await l.close();
    }
    _rtcLinks.clear();
    final code = _code;
    if (_host && code != null) {
      try {
        await _signaling.closeRoom(code);
      } on Object {
        // sin red: lo limpia el TTL
      }
    } else {
      await _cleanupClientDoc();
    }
  }
}

/// Candidatos ICE remotos que llegan antes de la descripción remota:
/// se guardan y se aplican después.
class _IceQueue {
  _IceQueue(this.pc);
  final RTCPeerConnection pc;
  final _pending = <RTCIceCandidate>[];
  bool ready = false;

  void add(Map<String, dynamic> m) {
    final cand = m['candidate'];
    if (cand is! String) return;
    final idx = m['sdpMLineIndex'];
    final c = RTCIceCandidate(
        cand, m['sdpMid'] as String?, idx is num ? idx.toInt() : null);
    if (ready) {
      unawaited(pc.addCandidate(c).catchError((Object _) {}));
    } else {
      _pending.add(c);
    }
  }

  void remoteReady() {
    ready = true;
    for (final c in _pending) {
      unawaited(pc.addCandidate(c).catchError((Object _) {}));
    }
    _pending.clear();
  }
}

/// Un `RTCDataChannel` (y su `RTCPeerConnection`) como [PeerLink].
class _RtcLink implements LossyPeerLink {
  _RtcLink(this._pc, {required void Function(_RtcLink) onClosed})
      : _onClosed = onClosed {
    _pc.onConnectionState = (s) {
      if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
          s == RTCPeerConnectionState.RTCPeerConnectionStateClosed) {
        unawaited(close());
      }
    };
  }

  final RTCPeerConnection _pc;
  final void Function(_RtcLink) _onClosed;
  RTCDataChannel? _channel;
  RTCDataChannel? _lossy;
  bool _lossyOpen = false;
  final _in = StreamController<String>();
  final _subs = <StreamSubscription<Object?>>[];
  bool _closed = false;

  void attach(RTCDataChannel channel, {void Function()? onOpen}) {
    _channel = channel;
    channel.onMessage = (m) {
      if (!m.isBinary && !_in.isClosed) _in.add(m.text);
    };
    channel.onDataChannelState = (s) {
      if (s == RTCDataChannelState.RTCDataChannelOpen) onOpen?.call();
      if (s == RTCDataChannelState.RTCDataChannelClosed) unawaited(close());
    };
    if (channel.state == RTCDataChannelState.RTCDataChannelOpen) onOpen?.call();
  }

  /// The lossy lane: its messages join the same [incoming] stream.
  void attachLossy(RTCDataChannel channel) {
    _lossy = channel;
    channel.onMessage = (m) {
      if (!m.isBinary && !_in.isClosed) _in.add(m.text);
    };
    channel.onDataChannelState = (s) {
      _lossyOpen = s == RTCDataChannelState.RTCDataChannelOpen;
    };
    _lossyOpen = channel.state == RTCDataChannelState.RTCDataChannelOpen;
  }

  @override
  void sendLossy(String text) {
    final ch = _lossy;
    if (_closed || ch == null || !_lossyOpen) return send(text);
    unawaited(ch.send(RTCDataChannelMessage(text)).catchError((Object _) {}));
  }

  @override
  int get queued =>
      (_channel?.bufferedAmount ?? 0) + (_lossy?.bufferedAmount ?? 0);

  bool _opened = false;
  Timer? _expiry;

  /// Suscripción de señalización de este enlace (se corta con
  /// [stopSignaling] o al cerrar).
  void addSubscription(StreamSubscription<Object?> s) {
    if (_closed || _opened) {
      unawaited(s.cancel());
    } else {
      _subs.add(s);
    }
  }

  /// Canal abierto: corta la señalización (listeners/consultas).
  void stopSignaling() {
    _opened = true;
    _expiry?.cancel();
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
  }

  /// Cierra el enlace si a los [after] el canal no abrió.
  void expireUnlessOpen(Duration after) {
    _expiry?.cancel();
    _expiry = Timer(after, () {
      if (!_opened) unawaited(close());
    });
  }

  @override
  Stream<String> get incoming => _in.stream;

  @override
  void send(String text) {
    final ch = _channel;
    if (_closed || ch == null) return;
    unawaited(ch.send(RTCDataChannelMessage(text)).catchError((Object _) {}));
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _expiry?.cancel();
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
    try {
      await _lossy?.close();
    } on Object {
      // ya cerrado
    }
    try {
      await _channel?.close();
    } on Object {
      // ya cerrado
    }
    try {
      await _pc.close();
      await _pc.dispose();
    } on Object {
      // ya cerrado
    }
    if (!_in.isClosed) unawaited(_in.close());
    _onClosed(this);
  }
}
