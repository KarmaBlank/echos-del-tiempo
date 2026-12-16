import '../instruments.dart';
import '../music_dsl.dart';
import '../music_score.dart';

/// Vigil's own theme (survivor.md § 13.22): one ocarina melody in Re
/// dorian that grows with the night instead of a list of pieces.
///
/// The three layers share key, tempo (112 bpm) and length (16 bars of
/// 4/4, ≈ 34 s), so the change between them sounds like the same piece
/// getting thicker, never like a new song:
/// - calm: soft ocarina, a long pad and a plucked bass on the one;
/// - horde: the same plus arpeggio, walking bass and a light beat;
/// - boss: the melody doubled, brass stabs and the full beat.
///
/// [vigilDawn] closes the run: the melody's first phrase turned major.
const _a = 'Dm C Bb C Dm F C A';
const _b = 'Bb C Dm Am Bb C Dm A';

String get _melody => join([
      bar('D5:6 A4:2 C5:4 D5:4'),
      bar('E5:6 D5:2 C5:4 A4:4'),
      bar('F5:6 E5:2 D5:4 Bb4:4'),
      bar('C5:8 E5:4 G5:4'),
      bar('A5:6 G5:2 F5:4 D5:4'),
      bar('C5:6 F5:2 A5:4 G5:4'),
      bar('G5:4 E5:4 C5:4 E5:4'),
      bar('C#5:12 E5:4'),
      bar('D5:4 F5:4 Bb5:8'),
      bar('A5:4 G5:4 E5:8'),
      bar('F5:6 E5:2 D5:4 A4:4'),
      bar('C5:6 E5:2 A5:8'),
      bar('Bb5:6 A5:2 G5:4 F5:4'),
      bar('E5:6 G5:2 C6:8'),
      bar('A5:4 F5:4 D5:4 F5:4'),
      bar('E5:8 C#5:8'),
    ]);

String get _chords => ch('$_a $_b', 16);

Song vigilCalm() => Song(
      id: 'vigil.calm',
      title: 'Vigilia (calma)',
      bpm: 112,
      tracks: [
        Track('ocarina', Inst.ocarinaSoft, _melody),
        Track('colchón', Inst.pad, comp(_chords, 'x:16', center: 62), gain: 0.7),
        Track('bajo', Inst.bassPluck, bassLine(_chords, 'R:4 .:12')),
      ],
    );

Song vigilHorde() {
  final beat = bar('k:4 h:4 s:4 h:4', drums: true);
  final fill = bar('k:4 h:4 s:2 s:2 T:2 t:2', drums: true);
  return Song(
    id: 'vigil.horde',
    title: 'Vigilia (horda)',
    bpm: 112,
    tracks: [
      Track('ocarina', Inst.ocarina.copyWith(volume: 0.34), _melody),
      Track('colchón', Inst.pad, comp(_chords, 'x:16', center: 62), gain: 0.55),
      Track('arpegio', Inst.arp, arp(_chords, rhythm: 'x:2'), gain: 0.6),
      Track('bajo', Inst.bass, bassLine(_chords, 'R:4 5:4 8:4 5:4')),
      Track.drums('batería', join([rep(beat, 7), fill, rep(beat, 7), fill]),
          gain: 0.5),
    ],
  );
}

Song vigilBoss() {
  final beat = bar('k:2 h:2 s:2 h:1 k:1 k:2 h:2 s:2 h:2', drums: true);
  final fill = bar('k:2 s:1 s:1 s:2 s:1 s:1 T:2 T:2 t:2 t:2', drums: true);
  final crash = bar('c+k:2 h:2 s:2 h:1 k:1 k:2 h:2 s:2 h:2', drums: true);
  return Song(
    id: 'vigil.boss',
    title: 'Vigilia (jefe)',
    bpm: 112,
    tracks: [
      Track('ocarina', Inst.ocarina.copyWith(volume: 0.36), _melody),
      Track('doble', Inst.leadDouble, shift(_melody, -12)),
      Track('metales', Inst.brass,
          comp(_chords, 'x:2 .:2 x:2 .:10', center: 62, count: 3)),
      Track('arpegio', Inst.arp, arp(_chords, rhythm: 'x:1'), gain: 0.55),
      Track('bajo', Inst.bassStaccato, bassLine(_chords, 'R:2 R:2 8:2 R:2 5:2 R:2 8:2 5:2')),
      Track.drums('batería',
          join([crash, rep(beat, 6), fill, crash, rep(beat, 6), fill]),
          gain: 0.65),
    ],
  );
}

/// The dawn: the run is over and the night breaks. The first phrase of
/// the theme in Re major, slow, and a long held chord.
Song vigilDawn() {
  const chords = 'D:16 G:16 A:16 D:16';
  return Song(
    id: 'jingle.vigilDawn',
    title: 'Vigilia (alba)',
    bpm: 140,
    loop: false,
    tracks: [
      Track('ocarina', Inst.ocarina.copyWith(volume: 0.36),
          join([
            bar('D5:6 A4:2 C#5:4 D5:4'),
            bar('E5:6 D5:2 B4:4 G5:4'),
            bar('F#5:6 E5:2 C#5:4 E5:4'),
            bar('D5:14 .:2'),
          ])),
      Track('colchón', Inst.pad, comp(chords, 'x:16', center: 62), gain: 0.8),
      Track('bajo', Inst.bassPluck, bassLine(chords, 'R:8 5:8')),
    ],
  );
}
