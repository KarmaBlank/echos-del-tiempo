import 'dart:io';

import 'package:echos_del_tiempo/core/audio/music/music_renderer.dart';
import 'package:echos_del_tiempo/core/audio/music/tracks/vigil_anthem.dart';
import 'package:flutter_test/flutter_test.dart';

/// Renders Vigil's announcement music at 44.1 kHz for the social clips
/// (`flutter test tool/music/render_vigil_promo_test.dart`).
void main() {
  test('render', () {
    final out = Platform.environment['OUT'] ?? 'build/promo';
    Directory(out).createSync(recursive: true);
    const r = MusicRenderer(sampleRate: 44100);
    File('$out/vigil_anthem.wav').writeAsBytesSync(r.renderWav(vigilAnthem()));
    File('$out/vigil_title_hit.wav').writeAsBytesSync(r.renderWav(vigilTitleHit()));
  }, timeout: const Timeout(Duration(minutes: 5)));
}
