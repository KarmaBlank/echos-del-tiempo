import '../instruments.dart';
import '../music_dsl.dart';
import '../music_score.dart';

/// Vigil's anthem (music.md § 9): synthwave in A minor at 118 bpm, with
/// a bass and pad that pump with the kick. Intro, build, two drops, a
/// breath and a last drop that ends on one hit (≈ 67 s). Used for the
/// announcement and, as a loop, for the menu.
const _intro = 'Am F C G';
const _a = 'Am F C G Am F C G';
const _b = 'F G Am Am F G E E';

String get _leadA4 => join([
      bar('A4:3 C5:3 E5:2 A5:4 G5:2 E5:2'),
      bar('F5:6 E5:2 C5:4 A4:4'),
      bar('G4:3 C5:3 E5:2 G5:4 E5:2 C5:2'),
      bar('D5:6 B4:2 G4:8'),
    ]);

String get _leadA => join([
      _leadA4,
      bar('A4:3 C5:3 E5:2 A5:4 B5:2 C6:2'),
      bar('C6:6 A5:2 F5:4 A5:4'),
      bar('G5:4 E5:4 C5:4 E5:4'),
      bar('D5:8 B4:4 D5:4'),
    ]);

String get _leadB => join([
      bar('A5:4 C6:4 A5:4 F5:4'),
      bar('G5:4 B5:4 D6:8'),
      bar('E6:6 D6:2 C6:4 B5:4'),
      bar('A5:12 E5:4'),
      bar('F5:4 A5:4 C6:4 A5:4'),
      bar('B5:4 D6:4 G5:8'),
      bar('G#5:6 B5:2 E6:8'),
      bar('E6:8 D6:4 B5:4'),
    ]);

String _rest(int bars) => rep('.:16', bars);

String _beat({bool crash = false}) => bar(
    '${crash ? 'c+K' : 'K'}:2 h:2 K+S+p:2 h:2 K:2 h:2 K+S+p:2 h:2',
    drums: true);

String get _roll =>
    bar('K+S:2 S:2 S:2 S:2 S:1 S:1 S:1 S:1 S:1 S:1 S:1 S:1', drums: true);

String _drop(int bars) =>
    join([_beat(crash: true), rep(_beat(), bars - 2), _roll]);

const _pump = 'R:2 8:2 R:2 8:2 R:2 8:2 R:2 8:2';

Song vigilAnthem() {
  final all = ch('$_intro $_intro $_a $_b $_intro $_intro Am', 16);
  final drums = join([
    _rest(2),
    bar('h:2 h:2 h:2 h:2 h:2 h:2 h:2 h:2', drums: true),
    _roll,
    rep(bar('K:4 K:4 K:4 K:4', drums: true), 3),
    _roll,
    _drop(8),
    _drop(8),
    _rest(3),
    _roll,
    _drop(4),
    bar('c+K:16', drums: true),
  ]);
  return Song(
    id: 'vigil.anthem',
    title: 'Vigilia (himno)',
    bpm: 118,
    loop: false,
    peak: 0.85,
    drive: 2.6,
    tracks: [
      Track('melodía', Inst.synthLead,
          join([_rest(8), _leadA, _leadB, _rest(4), _leadA4, 'A5:16'])),
      Track('colchón', Inst.synthPad, comp(all, 'x:16', center: 64, count: 3)),
      Track(
          'bajo',
          Inst.synthBass,
          join([
            _rest(4),
            bassLine(ch('$_intro $_a $_b', 16), _pump),
            _rest(4),
            bassLine(ch(_intro, 16), _pump),
            'A1:16',
          ])),
      Track('arpegio', Inst.synthArp,
          join([arp(ch('$_intro $_intro $_a $_b', 16), rhythm: 'x:1'), _rest(4), arp(ch('$_intro Am', 16), rhythm: 'x:1')])),
      Track('golpes', Inst.synthStab,
          join([_rest(16), comp(ch(_b, 16), 'x:3 x:3 x:2 .:8', center: 67, count: 3), _rest(9)])),
      Track.drums('batería', drums, gain: 0.9),
    ],
  );
}

/// The title card's hit: a crash, the kick and one wide A minor chord.
Song vigilTitleHit() => Song(
      id: 'vigil.titleHit',
      title: 'Vigilia (golpe de título)',
      bpm: 118,
      loop: false,
      peak: 0.85,
      tracks: [
        Track('acorde', Inst.synthPad.copyWith(pump: 0, release: 1.6, volume: 0.16),
            'A2+E3+A3+C4+E4:16'),
        Track('melodía', Inst.synthLead.copyWith(release: 1.2), 'A5:16'),
        Track('bajo', Inst.synthBass.copyWith(pump: 0, release: 1.2, gate: 1), 'A1:16'),
        Track.drums('batería', 'c+K+S:16'),
      ],
    );
