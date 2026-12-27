"""Mixes the sound of a clip recorded by vigil_clips_test.dart and muxes it.

The game's own sounds at the moment it asked for them, and its music
(rendered at 44.1 kHz from tool/music/render_vigil_zones_test.dart) with
the deck volumes it set. Usage: python vigil_clips_mix.py <clip dir>
<music dir> <ffmpeg> <out.mp4> [music gain, 0 = sound effects only]
"""
import json
import subprocess
import sys
import wave

import numpy as np

SR = 44100


def read(path):
    w = wave.open(path)
    sr, ch = w.getframerate(), w.getnchannels()
    x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float64) / 32768
    if ch > 1:
        x = x.reshape(-1, ch).mean(axis=1)
    if sr != SR:
        n = int(len(x) * SR / sr)
        x = np.interp(np.linspace(0, len(x) - 1, n), np.arange(len(x)), x)
    return x


def main(clip, music_dir, ffmpeg, out, music_gain='0.55'):
    log = json.load(open(f'{clip}/audio.json'))
    start, end = log['start'], log['end']
    n = int((end - start) * SR) + SR
    sfx = np.zeros(n)
    mus = np.zeros(n)
    cache = {}
    for e in log['sfx']:
        at = int((e['t'] - start) * SR)
        x = cache.setdefault(e['f'], read(f"{clip}/{e['f']}"))
        if at + len(x) <= 0 or at >= n:
            continue
        a, b = max(0, at), min(n, at + len(x))
        sfx[a:b] += x[a - at:b - at] * e['v']
    # Music: per deck, what plays since when, and its volume over time.
    decks = {}
    for e in log['music']:
        d = decks.setdefault(e['d'], {'plays': [], 'vols': []})
        if e['e'] == 'play':
            d['plays'].append((e['t'], e['id'], e['loop']))
            d['vols'].append((e['t'], e['v']))
        elif e['e'] == 'vol':
            d['vols'].append((e['t'], e['v']))
        elif e['e'] == 'stop':
            d['plays'].append((e['t'], None, False))
    t_axis = start + np.arange(n) / SR
    for d in decks.values():
        vt = np.array([v[0] for v in d['vols']] or [0])
        vv = np.array([v[1] for v in d['vols']] or [0])
        vol = np.interp(t_axis, vt, vv, left=vv[0], right=vv[-1])
        plays = d['plays'] + [(1e9, None, False)]
        for (t0, sid, loop), (t1, _, _) in zip(plays, plays[1:]):
            if sid is None:
                continue
            try:
                x = read(f'{music_dir}/{sid}.wav')
            except FileNotFoundError:
                print('missing music', sid)
                continue
            i0 = max(0, int((t0 - start) * SR))
            i1 = min(n, int((t1 - start) * SR))
            if i1 <= i0:
                continue
            pos = (np.arange(i0, i1) + int((start - t0) * SR))
            if loop:
                pos %= len(x)
            ok = (pos >= 0) & (pos < len(x))
            seg = np.zeros(i1 - i0)
            seg[ok] = x[pos[ok]]
            mus[i0:i1] += seg * vol[i0:i1]
    mix = mus * float(music_gain) + sfx * 0.8
    peak = np.abs(mix).max() or 1
    mix = np.tanh(mix / peak * 1.4) / np.tanh(1.4) * 0.89
    w = wave.open(f'{clip}/audio.wav', 'wb')
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((mix * 32767).astype(np.int16).tobytes())
    w.close()
    subprocess.run([ffmpeg, '-y', '-loglevel', 'error', '-i', f'{clip}/video.mp4',
                    '-i', f'{clip}/audio.wav', '-c:v', 'copy', '-c:a', 'aac',
                    '-b:a', '192k', '-ac', '2', '-shortest', out], check=True)


if __name__ == '__main__':
    main(*sys.argv[1:6])
