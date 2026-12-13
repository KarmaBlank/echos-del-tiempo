import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';

import '../../core/audio/audioplayers_music_player.dart';
import '../../core/audio/audioplayers_sfx_player.dart';
import '../../core/audio/music/music_service.dart';
import '../../core/audio/sfx_service.dart';
import '../../core/i18n/locale_id.dart';
import '../../core/i18n/string_tables.dart';
import '../../core/i18n/strings.dart';
import '../../core/update/release_channel.dart';
import '../../core/update/update_service.dart';
import '../../features/combat/presentation/sprite_catalog.dart';
import '../../games/survivor/data/survivor_save.dart';
import '../../games/survivor/net/webrtc_survivor_transport.dart';
import '../../games/survivor/presentation/survivor_audio.dart';
import '../../games/survivor/presentation/survivor_screens.dart';
import '../../games/survivor/presentation/survivor_sprites.dart';
import '../vigil_version.dart';
import 'firebase_bootstrap.dart';

/// Composition root of Ecos del Tiempo: Vigilia, the co-op survivor
/// (docs/specs/survivor.md). Same sprites and the same P2P rooms (WebRTC +
/// Firestore signaling) as the other games; its own rules, wire messages
/// and save file. Without Firebase it still runs, solo only. Updates come
/// from the `vigil-v` releases (docs/specs/vigil_distribution.md).
///   flutter run -d windows -t lib/app/flavors/main_survivor.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final tables = await StringTables.load(rootBundle.loadString);
  final catalog = await SpriteCatalog.load();
  final sprites = await SurvivorSprites.load(catalog);
  final signaling = await resolveP2PSignaling();
  final store = SurvivorSaveStore();
  runApp(SurvivorApp(
    deps: SurvivorDeps(
      strings: CatalogStrings(tables, LocaleId.source),
      sprites: sprites,
      store: store,
      transport: signaling == null
          ? null
          : () => WebRtcSurvivorTransport(signaling()),
      updates: GitHubUpdateService(
          currentVersion: vigilVersion, channel: ReleaseChannel.vigil),
      audio: SurvivorAudio(
        music: MusicService(
            player: AudioplayersMusicPlayer(), render: renderSongInIsolate),
        sfx: SfxService(player: AudioplayersSfxPlayer()),
        dir: store.dir,
      ),
    ),
  ));
}
