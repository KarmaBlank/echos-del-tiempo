import 'dart:io';
import 'dart:typed_data';

import 'sfx_files.dart' show sfxExtOf;
import 'sfx_service.dart';

/// Scene recordings (docs/specs/scene_director.md § 6): plays through
/// [inner] and also writes one line per sound to [logPath]
/// (`epoch µs <tab> volume <tab> file`), so the recorder lays the game's
/// own SFX under the video, with no music and no other app's sound.
class SfxTapPlayer implements SfxPlayer {
  SfxTapPlayer(this.inner, this.logPath);

  final SfxPlayer inner;
  final String logPath;
  final _files = <Uint8List, String>{};
  Directory? _dir;

  String _fileFor(Uint8List wav) => _files[wav] ??= () {
        final dir = _dir ??= Directory.systemTemp.createTempSync('ecos_tap_');
        final f = File('${dir.path}${Platform.pathSeparator}'
            's${_files.length}.${sfxExtOf(wav)}')
          ..writeAsBytesSync(wav, flush: true);
        return f.path;
      }();

  @override
  Future<void> play(Uint8List wav, {double volume = 1}) {
    try {
      File(logPath).writeAsStringSync(
          '${DateTime.now().microsecondsSinceEpoch}\t$volume\t${_fileFor(wav)}\n',
          mode: FileMode.append,
          flush: true);
    } catch (_) {}
    return inner.play(wav, volume: volume);
  }
}
