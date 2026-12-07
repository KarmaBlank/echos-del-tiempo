import 'dart:async';

import 'package:echos_del_tiempo/features/world/presentation/session_controller.dart';
import 'package:echos_del_tiempo/game_engine/models/profile_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../game_engine/session_test_helpers.dart';

/// Early access audit: the hold-repeat timers (tool hold, mine hold)
/// kept firing on a disposed controller.
void main() {
  test('dispose cancels the hold timers', () {
    final timers = <Timer>[];
    runZoned(() {
      final c = SessionController(
        engine: sessionEngine(),
        store: InMemoryProfileStore(newProfile('Ana', 'guerrero')),
        clock: const SessionClock(autoStart: false),
      );
      c.holdStart();
      expect(c.holding, isTrue);
      expect(timers.where((t) => t.isActive), isNotEmpty);
      c.dispose();
    },
        zoneSpecification: ZoneSpecification(
            createPeriodicTimer: (self, parent, zone, d, f) {
          final t = parent.createPeriodicTimer(zone, d, f);
          timers.add(t);
          return t;
        }));
    expect(timers.where((t) => t.isActive), isEmpty);
  });
}
