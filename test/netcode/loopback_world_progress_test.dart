import 'package:echos_del_tiempo/features/world/presentation/session_controller.dart';
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/profile_store.dart';
import 'package:echos_del_tiempo/netcode/contracts/net_session.dart';
import 'package:echos_del_tiempo/netcode/loopback/loopback_net_session.dart';
import 'package:flutter_test/flutter_test.dart';

import '../game_engine/session_test_helpers.dart';

/// Host + guest over the real protocol: the guest sees and uses the zones
/// the host's world opened (worldgen.md § 6.4).
void main() {
  test('a new guest sees every zone of the host world', () async {
    final hub = LoopbackHub();
    Future<SessionController> make(String name, int zone,
        {String? code}) async {
      final p = newProfile(name, 'guerrero').copyWith(unlockedZone: zone);
      final n = LoopbackNetSession(hub);
      await n.connect(SessionConfig(profile: p, roomCode: code));
      final c = SessionController(
          engine: sessionEngine(zones: true),
          store: InMemoryProfileStore(code == null ? p : null),
          clock: const SessionClock(autoStart: false),
          net: n);
      addTearDown(c.dispose);
      await c.start();
      return c;
    }

    final host = await make('Host', 4);
    final low = await make('Ana', 1, code: host.net!.roomCode);
    final high = await make('Bea', 9, code: host.net!.roomCode);
    for (var i = 0; i < 4; i++) {
      for (final c in [low, high]) {
        c.advance(0.05);
      }
      await pumpEventQueue();
      host.advance(0.05);
      await pumpEventQueue();
    }
    for (final c in [host, low, high]) {
      expect(c.town.openZone, 4);
      expect(c.worldZone, 4);
      expect(c.travelLocked(kRuinas), isNull);
      expect([for (final z in c.zones) z.unlocked],
          [for (var z = 1; z <= 10; z++) z <= 4]);
    }
  });
}
