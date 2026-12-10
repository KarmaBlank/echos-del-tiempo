import 'dart:convert';

import 'package:echos_del_tiempo/netcode/contracts/net_session.dart';
import 'package:echos_del_tiempo/netcode/loopback/loopback_net_session.dart';
import 'package:echos_del_tiempo/netcode/protocol/wire.dart';
import 'package:flutter_test/flutter_test.dart';

import '../game_engine/session_test_helpers.dart';

/// Un protocolo por juego (docs/specs/netcode.md § "Un protocolo por
/// juego"): Mundo y Travesía no comparten salas.
void main() {
  test('Mundo en 131 (93 equipo de oficios v2, 94 plano de bioma v4, 95 mapa de mazmorra, 96 botín en el suelo, 97 sin convocatoria, 98 interior de la tienda, 99 aviso de la fuente, 100 animales de granja, 101 reforma del Granjero, 105 casa propia, 107 mineros con reservas e interpolación, 108 cocina del pueblo, 109 auto-pesca por sala, 110 entradas sin arbustos, 111 hacha y marcas de rumores, 112 todo árbol interior se tala, 113 recoger de la vagoneta, pararrayos y venta de comidas, corrales que buscan entrada y azada que limpia, caminos solo de los jugadores, 121 ánimo del pueblo y tajo, 122 botín silencioso, 123 Coliseo, 124 equipos del Coliseo, 125 aprendices, 126 ayudas de los aprendices, 127 ayudas de los aprendices con espera, 128 el vecino investiga y se lo rescata, 129 entrenamiento diario de Kael, 130 eventos de oficio, 131 eventos de oficio en el mundo) y Travesía arranca su secuencia en 1', () {
    expect(WireGame.mundo.protocol, 135);
    expect(kProtocolVersion, 135);
    expect(WireGame.travesia.protocol, 6);
    expect(WireGame.mundo.id, isNot(WireGame.travesia.id));
  });

  test('hello lleva g; uno viejo sin g se decodifica como null', () {
    final codec = WireCodec();
    final p = newProfile('Ana', 'maga');
    final t = codec.encode(HelloMessage(p,
        game: 'travesia', version: kTravesiaProtocolVersion));
    expect(jsonDecode(t)['g'], 'travesia');
    expect((codec.decode(t) as HelloMessage).game, 'travesia');
    final old = Map<String, Object?>.from(
        jsonDecode(codec.encode(HelloMessage(p))) as Map)
      ..remove('g');
    expect((codec.decode(jsonEncode(old)) as HelloMessage).game, isNull);
  });

  test('reject game nombra el juego del host', () {
    const r = RejectMessage(RejectReason.game, game: 'travesia');
    expect(r.text, contains('Echoes of the Unwritten Paradox'));
    final codec = WireCodec();
    final back = codec.decode(codec.encode(r)) as RejectMessage;
    expect(back.reason, RejectReason.game);
    expect(back.game, 'travesia');
  });

  group('sala por loopback', () {
    late LoopbackHub hub;
    final opened = <NetSession>[];
    setUp(() => hub = LoopbackHub());
    tearDown(() async {
      for (final n in opened) {
        await n.disconnect();
      }
      opened.clear();
    });

    Future<LoopbackNetSession> open(WireGame g, {String? code}) async {
      final n = LoopbackNetSession(hub, game: g);
      opened.add(n);
      await n.connect(SessionConfig(
          profile: newProfile(code == null ? 'Host' : 'Ana', 'guerrero'),
          roomCode: code));
      return n;
    }

    test('mismo juego entra', () async {
      final h = await open(WireGame.travesia);
      final ok = await open(WireGame.travesia, code: h.roomCode);
      expect(ok.localId, 'p1');
    });

    test('Mundo no entra a una sala de Travesía', () async {
      final h = await open(WireGame.travesia);
      await expectLater(
          open(WireGame.mundo, code: h.roomCode),
          throwsA(isA<NetException>().having((e) => e.message, 'message',
              contains('Echoes of the Unwritten Paradox'))));
    });

    test('Travesía no entra a una sala de Mundo', () async {
      final h = await open(WireGame.mundo);
      await expectLater(
          open(WireGame.travesia, code: h.roomCode),
          throwsA(isA<NetException>().having((e) => e.message, 'message',
              contains('«Echoes of the Unwritten»'))));
    });
  });
}
