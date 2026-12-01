// Coliseum identity (docs/specs/tournament.md § 3).
import 'dart:convert';
import 'dart:io';

import 'package:echos_del_tiempo/features/characters/data/account_repository.dart';
import 'package:echos_del_tiempo/features/characters/data/account_store.dart';
import 'package:echos_del_tiempo/features/characters/domain/account.dart';
import 'package:echos_del_tiempo/game_engine/models/duel_key.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_engine.dart';
import 'package:echos_del_tiempo/netcode/contracts/net_session.dart';
import 'package:echos_del_tiempo/netcode/loopback/loopback_net_session.dart';
import 'package:echos_del_tiempo/netcode/protocol/wire.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

class _BrokenStore extends InMemoryAccountStore {
  _BrokenStore(super.initial);

  bool broken = true;

  @override
  Future<void> save(Account account) async {
    if (broken) throw const FileSystemException('full');
    await super.save(account);
  }
}

void main() {
  Account account() => Account()
      .add(newProfile('Ana', 'maga'))!
      .add(newProfile('Ana', 'maga'))!;

  test('keys are 128 random bits and anything else is refused', () {
    final keys = {for (var i = 0; i < 200; i++) DuelKey.create()};
    expect(keys, hasLength(200));
    for (final k in keys) {
      expect(DuelKey.parse(k), k);
    }
    for (final bad in [null, 1, '', 'c1', 'A' * 32, 'a' * 31, 'a' * 33]) {
      expect(DuelKey.parse(bad), isNull);
    }
  });

  test('a key is saved once and survives playing and reloading', () async {
    final store = InMemoryAccountStore(account());
    final repo = AccountRepository(store);
    final keys = AccountDuelKeyStore(repo);
    final key = await keys.load();
    expect(DuelKey.parse(key), isNotNull);
    expect(await keys.load(), key);
    await SelectedCharacterProfileStore(repo)
        .save(newProfile('Other', 'maga'));
    expect(await keys.load(), key);
    final again = AccountRepository(InMemoryAccountStore(Account.fromJson(
        jsonDecode(jsonEncode(repo.current!.toJson()))
            as Map<String, Object?>)));
    expect(await AccountDuelKeyStore(again).load(), key);
    // Another character of the account is someone else.
    await repo.update((a) => a.select('c1'));
    expect(await keys.load(), isNot(key));
  });

  test('a key that could not be saved is never used', () async {
    final store = _BrokenStore(account());
    final repo = AccountRepository(store,
        retryDelays: const [Duration(hours: 1)]);
    final keys = AccountDuelKeyStore(repo);
    expect(await keys.load(), isNull);
    expect(await keys.load(), isNull);
    store.broken = false;
    final key = await keys.load();
    expect(key, isNotNull);
    expect(repo.savedDuelKey(repo.current!.selectedId!), key);
    await repo.flush();
  });

  test('a copied character loses the repeated key', () {
    final key = DuelKey.create();
    final json = jsonDecode(jsonEncode(account().toJson()))
        as Map<String, Object?>;
    for (final c in json['chars']! as List) {
      (c as Map)['dk'] = key;
    }
    final a = Account.fromJson(json);
    expect([for (final c in a.characters) c.duelKey], [key, null]);
  });

  test('two connections with one key: only the first one has it', () {
    final engine = WorldEngine(sessionEngine(freeMovement: true));
    final w = engine.create(engine.engine.create());
    final key = DuelKey.create(), other = DuelKey.create();
    // Same name and class, another key: someone else.
    engine.addPlayer(w, 'h', newProfile('Ana', 'maga'), duelKey: other);
    engine.addPlayer(w, 'p1', newProfile('Ana', 'maga'), duelKey: key);
    engine.addPlayer(w, 'p2', newProfile('Ana', 'maga'), duelKey: key);
    expect(w.duelKeyOf('h'), other);
    expect(w.duelKeyOf('p1'), key);
    expect(w.duelKeyOf('p2'), isNull);
    expect(w.playerOfKey(key), 'p1');
    engine.removePlayer(w, 'p1');
    expect(w.playerOfKey(key), 'p2');
    engine.removePlayer(w, 'p2');
    expect(w.playerOfKey(key), isNull);
  });

  for (final game in [WireGame.mundo, WireGame.travesia]) {
    test('${game.id}: only the host can ever see a key', () async {
      final hub = LoopbackHub();
      final host = LoopbackNetSession(hub, game: game);
      final client = LoopbackNetSession(hub, game: game);
      final joined = host.events
          .firstWhere((e) => e is PeerJoinedEvent)
          .then((e) => e as PeerJoinedEvent);
      await host.connect(SessionConfig(profile: newProfile('Ana', 'maga')));
      final key = DuelKey.create();
      await client.connect(SessionConfig(
          profile: newProfile('Beto', 'maga'),
          roomCode: host.roomCode,
          duelKey: key));
      final e = await joined;
      expect(e.duelKey, game == WireGame.mundo ? key : null);

      final engine = WorldEngine(sessionEngine(freeMovement: true));
      final w = engine.create(engine.engine.create());
      engine.addPlayer(w, 'h', newProfile('Ana', 'maga'),
          duelKey: DuelKey.create());
      engine.addPlayer(w, e.peerId, e.profile, duelKey: key);
      final codec = WireCodec();
      for (final r in w.rooms.values) {
        for (final k in w.duelKeys.values) {
          expect(codec.encode(StateMessage(r, const [])), isNot(contains(k)));
          expect(codec.stateBody(r), isNot(contains(k)));
        }
      }
      await client.disconnect();
      await host.disconnect();
    });
  }
}
