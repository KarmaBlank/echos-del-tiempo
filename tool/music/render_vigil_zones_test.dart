import 'dart:io';

import 'package:echos_del_tiempo/core/audio/music/music_renderer.dart';
import 'package:echos_del_tiempo/core/audio/music/tracks/vigil_theme.dart';
import 'package:echos_del_tiempo/core/audio/music/tracks/vigil_zones.dart';
import 'package:flutter_test/flutter_test.dart';

/// Renders every Vigil synthwave loop to WAV to listen to them
/// (`flutter test tool/music/render_vigil_zones_test.dart`).
void main() {
  test('render', () {
    final out = Platform.environment['OUT'] ?? 'build/vigil_music';
    Directory(out).createSync(recursive: true);
    const r = MusicRenderer(sampleRate: 44100);
    for (final s in [...vigilSynthSongs(), vigilDawn()]) {
      final sw = Stopwatch()..start();
      File('$out/${s.id}.wav').writeAsBytesSync(r.renderWav(s));
      // ignore: avoid_print
      print('${s.id} ${sw.elapsedMilliseconds} ms');
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
