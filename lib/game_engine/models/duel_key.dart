import 'dart:math';

/// Stable identity of a character for the Coliseum
/// (docs/specs/tournament.md § 3): 128 random bits as lowercase hex.
/// Private: only its owner and the host ever have it.
abstract final class DuelKey {
  static final _format = RegExp(r'^[0-9a-f]{32}$');

  static String create([Random? random]) {
    final r = random ?? Random.secure();
    return [
      for (var i = 0; i < 16; i++)
        r.nextInt(256).toRadixString(16).padLeft(2, '0')
    ].join();
  }

  /// [raw] if it is a valid key.
  static String? parse(Object? raw) =>
      raw is String && _format.hasMatch(raw) ? raw : null;
}

/// Where the key of the selected character comes from.
abstract interface class DuelKeyStore {
  /// The key, created and saved the first time; `null` if it could not be
  /// saved (an unsaved key is never used).
  Future<String?> load();
}

/// In memory (tests, builds without a data folder).
class InMemoryDuelKeyStore implements DuelKeyStore {
  InMemoryDuelKeyStore([this.key]);

  final String? key;

  @override
  Future<String?> load() async => key;
}
