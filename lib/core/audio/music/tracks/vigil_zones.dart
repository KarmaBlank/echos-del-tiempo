import '../instruments.dart';
import '../music_dsl.dart';
import '../music_score.dart';

/// Vigil's synthwave by map (music.md § 9). Each map has one theme in
/// three layers that share key, tempo and length (16 bars), so moving
/// between them sounds like the same song tightening:
/// - run: lead, pumping pad and bass, arpeggio, four on the floor;
/// - boss: the lead doubled, bass in sixteenths, chord stabs, busier
///   drums and more grit;
/// - final: all of that plus a high counter line, crashes every two
///   bars and the most grit, for the last boss.
class VigilZone {
  const VigilZone(this.id, this.bpm, this.chords, this.melodyA, this.melodyB);

  /// Map id (`forest`, `ruins`, ...); the songs are `vigil.<id>`,
  /// `vigil.<id>.boss` and `vigil.<id>.final`.
  final String id;
  final double bpm;

  /// Eight chords (one per bar), played twice.
  final String chords;

  /// Eight bars each: the first and second half of the loop.
  final List<String> melodyA, melodyB;
}

const vigilZones = <VigilZone>[
  VigilZone('forest', 116, 'Am F C G Am F C G', [
    'E5:4 A5:4 G5:2 E5:2 C5:4',
    'F5:6 G5:2 A5:4 C6:4',
    'G5:6 E5:2 C5:4 E5:4',
    'D5:4 G5:4 B5:8',
    'C6:6 B5:2 A5:4 E5:4',
    'F5:4 A5:4 C6:4 A5:4',
    'G5:4 E5:4 G5:4 C6:4',
    'B5:8 D6:4 B5:4',
  ], [
    'E5:4 A5:4 G5:2 E5:2 C5:4',
    'F5:6 G5:2 A5:4 C6:4',
    'G5:6 E5:2 C5:4 E5:4',
    'D5:4 G5:4 B5:8',
    'A5:4 C6:4 E6:8',
    'D6:6 C6:2 A5:8',
    'G5:4 C6:4 E6:4 C6:4',
    'B5:12 G5:4',
  ]),
  VigilZone('ruins', 112, 'Dm Bb C Am Dm Bb Gm A', [
    'D5:6 F5:2 A5:8',
    'Bb5:6 A5:2 F5:4 D5:4',
    'E5:6 G5:2 C6:8',
    'A5:4 G5:4 E5:8',
    'F5:4 A5:4 D6:8',
    'D6:6 C6:2 Bb5:4 F5:4',
    'G5:4 Bb5:4 D6:4 Bb5:4',
    'C#6:8 A5:4 E5:4',
  ], [
    'D5:6 F5:2 A5:8',
    'Bb5:6 A5:2 F5:4 D5:4',
    'E5:6 G5:2 C6:8',
    'A5:4 G5:4 E5:8',
    'A5:4 D6:4 F6:8',
    'F6:6 E6:2 D6:8',
    'Bb5:4 D6:4 G6:4 D6:4',
    'E6:12 C#6:4',
  ]),
  VigilZone('frost', 108, 'Em C D Bm Em C D B', [
    'B4:8 E5:4 G5:4',
    'G5:6 E5:2 C5:8',
    'D5:4 F#5:4 A5:8',
    'F#5:12 D5:4',
    'E5:4 G5:4 B5:8',
    'C6:6 B5:2 G5:8',
    'A5:4 F#5:4 D5:4 F#5:4',
    'D#5:8 F#5:4 B5:4',
  ], [
    'B4:8 E5:4 G5:4',
    'G5:6 E5:2 C5:8',
    'D5:4 F#5:4 A5:8',
    'F#5:12 D5:4',
    'G5:4 B5:4 E6:8',
    'E6:6 D6:2 C6:8',
    'A5:4 D6:4 F#6:4 D6:4',
    'D#6:12 B5:4',
  ]),
  VigilZone('ash', 124, 'Cm Ab Eb Bb Cm Ab Eb Bb', [
    'C5:2 C5:2 Eb5:2 G5:2 C6:4 G5:4',
    'Ab5:2 Ab5:2 G5:2 F5:2 Eb5:4 C5:4',
    'Eb5:2 G5:2 Bb5:2 G5:2 Eb6:4 Bb5:4',
    'D6:4 C6:4 Bb5:8',
    'C6:2 C6:2 Bb5:2 G5:2 Eb5:4 G5:4',
    'Ab5:4 C6:4 Eb6:8',
    'G5:2 Bb5:2 Eb6:2 Bb5:2 G6:4 F6:4',
    'D6:8 F6:4 D6:4',
  ], [
    'C5:2 C5:2 Eb5:2 G5:2 C6:4 G5:4',
    'Ab5:2 Ab5:2 G5:2 F5:2 Eb5:4 C5:4',
    'Eb5:2 G5:2 Bb5:2 G5:2 Eb6:4 Bb5:4',
    'D6:4 C6:4 Bb5:8',
    'Eb6:2 Eb6:2 D6:2 C6:2 G5:4 C6:4',
    'Ab5:4 C6:4 F6:8',
    'G6:4 F6:4 Eb6:4 Bb5:4',
    'D6:12 Bb5:4',
  ]),
  VigilZone('void', 120, 'F#m D E C# F#m D E C#', [
    'C#5:6 F#5:2 A5:8',
    'A5:6 F#5:2 D5:8',
    'E5:4 G#5:4 B5:8',
    'F5:4 G#5:4 C#6:8',
    'F#5:4 A5:4 C#6:8',
    'D6:6 C#6:2 A5:8',
    'B5:4 G#5:4 E5:4 G#5:4',
    'C#6:8 F5:4 G#5:4',
  ], [
    'C#5:6 F#5:2 A5:8',
    'A5:6 F#5:2 D5:8',
    'E5:4 G#5:4 B5:8',
    'F5:4 G#5:4 C#6:8',
    'A5:4 C#6:4 F#6:8',
    'F#6:6 E6:2 D6:8',
    'E6:4 B5:4 G#5:4 B5:4',
    'C#6:12 G#5:4',
  ]),
];

/// The menu: the anthem's two drops (A minor, 118 bpm) as a loop.
const vigilMenuZone = VigilZone('menu', 118, 'Am F C G Am F C G', [
  'A4:3 C5:3 E5:2 A5:4 G5:2 E5:2',
  'F5:6 E5:2 C5:4 A4:4',
  'G4:3 C5:3 E5:2 G5:4 E5:2 C5:2',
  'D5:6 B4:2 G4:8',
  'A4:3 C5:3 E5:2 A5:4 B5:2 C6:2',
  'C6:6 A5:2 F5:4 A5:4',
  'G5:4 E5:4 C5:4 E5:4',
  'D5:8 B4:4 D5:4',
], [
  'A5:4 C6:4 A5:4 F5:4',
  'G5:4 B5:4 D6:8',
  'E6:6 D6:2 C6:4 B5:4',
  'A5:12 E5:4',
  'F5:4 A5:4 C6:4 A5:4',
  'B5:4 D6:4 G5:8',
  'G#5:6 B5:2 E6:8',
  'E6:8 D6:4 B5:4',
]);

/// How hard a layer plays.
enum VigilLayer { run, boss, last }

String vigilSongId(String zone, VigilLayer layer) => switch (layer) {
      VigilLayer.run => 'vigil.$zone',
      VigilLayer.boss => 'vigil.$zone.boss',
      VigilLayer.last => 'vigil.$zone.final',
    };

Song vigilZoneSong(VigilZone z, VigilLayer layer, {String? chordsB}) {
  // The menu's second half has its own chords.
  final chords =
      ch('${z.chords} ${chordsB ?? z.chords}', 16);
  final melody = join([for (final b in [...z.melodyA, ...z.melodyB]) bar(b)]);
  final hard = layer != VigilLayer.run;
  final last = layer == VigilLayer.last;

  String drumBar(int i) {
    final crash = i % 8 == 0 || (last && i.isEven);
    final c = crash ? 'c+' : '';
    if (i % 4 == 3) {
      return hard
          ? bar('K+S:2 S:1 S:1 T:2 T:1 T:1 t:2 t:1 t:1 S:1 S:1 S:1 S:1',
              drums: true)
          : bar('K:2 h:2 K+S+p:2 h:2 K:2 h:2 S:1 S:1 S:1 S:1', drums: true);
    }
    if (!hard) {
      return bar('${c}K:2 h:2 K+S+p:2 h:2 K:2 h:2 K+S+p:2 h:2', drums: true);
    }
    return bar(
        '${c}K:1 h:1 h:1 h:1 K+S+p:1 h:1 h:1 K:1 K:1 h:1 h:1 h:1 K+S+p:1 h:1 h:1 h:1',
        drums: true);
  }

  final drums = join([for (var i = 0; i < 16; i++) drumBar(i)]);
  final bass = bassLine(
      chords,
      hard
          ? 'R:1 R:1 8:1 R:1 R:1 R:1 8:1 R:1 R:1 R:1 8:1 R:1 R:1 5:1 8:1 5:1'
          : 'R:2 8:2 R:2 8:2 R:2 8:2 R:2 8:2');
  final tracks = [
    Track('melodía', Inst.synthLead, melody),
    Track('colchón', Inst.synthPad, comp(chords, 'x:16', center: 64, count: 3)),
    Track('bajo', Inst.synthBass.copyWith(lowpass: hard ? 1400 : 900), bass),
    Track('arpegio', Inst.synthArp, arp(chords, rhythm: hard ? 'x:1' : 'x:2')),
    Track.drums('batería', drums, gain: hard ? 0.95 : 0.85),
    if (hard)
      Track('doble', Inst.synthLead.copyWith(volume: 0.12, echoGain: 0),
          shift(melody, -12)),
    if (hard)
      Track('golpes', Inst.synthStab,
          comp(chords, 'x:3 x:3 x:2 .:2 x:2 x:2 x:2', center: 67, count: 3)),
    if (last)
      Track('contracanto', Inst.synthLead.copyWith(volume: 0.08, lowpass: 6500),
          shift(melody, 12)),
  ];
  return Song(
    id: vigilSongId(z.id, layer),
    title: 'Vigilia ${z.id} (${layer.name})',
    bpm: z.bpm,
    peak: 0.45,
    drive: switch (layer) {
      VigilLayer.run => 1.8,
      VigilLayer.boss => 2.4,
      VigilLayer.last => 3.0,
    },
    tracks: tracks,
  );
}

/// Every Vigil synthwave song: the menu loop and three layers per map.
List<Song> vigilSynthSongs() => [
      vigilZoneSong(vigilMenuZone, VigilLayer.run,
          chordsB: 'F G Am Am F G E E'),
      for (final z in vigilZones)
        for (final l in VigilLayer.values) vigilZoneSong(z, l),
    ];
