"""Record a scene of the trailer build (docs/specs/scene_director.md § 5).

    python tool/trailer/record_scene.py <scene-id> <seconds> [--vertical]
        [--out DIR] [--exe PATH] [--keep-open]

Opens the trailer build with ECHOES_SCENE (it enters the last world and
character played on its own), waits for the scene's ready file and records the window's
client area at 60 fps (1920x1080 h264). With --vertical it also writes a
1080x1920 cut of the centre (the camera follows the player).

Screen rules of the project: takes pantalla.lock in the shared notes
folder (waits while another session holds it), opens a single game,
closes only the game it opened and deletes the lock.
"""

import argparse
import re
import ctypes
import ctypes.wintypes as wt
import datetime
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCENES = ROOT / 'tool' / 'trailer' / 'scenes'
EXE = ROOT / 'build' / 'windows' / 'x64' / 'runner' / 'Release' / 'EchoesOfTheUnwritten.exe'
OUT = ROOT / 'docs' / 'business' / 'karmagames' / 'raw'
LOCK = Path(os.environ.get('LOCALAPPDATA', '')) / 'Claude-Data' / 'claude_pzs8sxrjxfjjc' / \
    'side-session-notes' / 'local_902db9c0-ab2a-4da5-a43b-4386f1b0584b' / 'pantalla.lock'
TITLE = 'Echoes of the Unwritten'

u = ctypes.windll.user32


def ffmpeg():
    import imageio_ffmpeg
    return imageio_ffmpeg.get_ffmpeg_exe()


def take_lock():
    while LOCK.exists() and time.time() - LOCK.stat().st_mtime < 20 * 60:
        print('pantalla.lock held, waiting…', flush=True)
        time.sleep(30)
    LOCK.write_text(f'record_scene.py {datetime.datetime.now():%Y-%m-%d %H:%M}\n',
                    encoding='utf-8')


def window():
    for _ in range(120):
        top = u.FindWindowW(None, TITLE)
        if top:
            return top, (u.FindWindowExW(top, 0, 'FLUTTERVIEW', None) or top)
        time.sleep(0.5)
    sys.exit('the game window never opened')


def client_rect(top):
    r = wt.RECT()
    u.GetClientRect(top, ctypes.byref(r))
    p = wt.POINT(0, 0)
    u.ClientToScreen(top, ctypes.byref(p))
    return p.x, p.y, r.right - r.left, r.bottom - r.top


# gdigrab's first frame lands a little after the process starts.
CAPTURE_LAG = 0.15


def isolated_save():
    """A throwaway copy of the player's data for this take. Scenes hand out
    gold, ingots and nodes: the real save must never see them."""
    tmp = Path(tempfile.mkdtemp(prefix='echoes_take_'))
    real = Path(os.environ['APPDATA']) / 'EcosDelTiempo'
    if real.exists():
        shutil.copytree(real, tmp / 'EcosDelTiempo',
                        ignore=shutil.ignore_patterns('*.lock', '*.log*'))
    return tmp


def frame_window(top, w, h):
    """Borderless window of exactly w x h at the screen's corner."""
    style = 0x80000000 | 0x10000000  # WS_POPUP | WS_VISIBLE
    r = wt.RECT()
    u.GetWindowRect(top, ctypes.byref(r))
    if (r.right - r.left, r.bottom - r.top) == (w, h) and r.top == 0:
        return
    u.SetWindowLongW(top, -16, ctypes.c_long(style - (1 << 32)))
    u.SetWindowPos(top, 0, 0, 0, w, h, 0x0020 | 0x0004 | 0x0400)


def record_framed(args, scene, top, sfx, done, out):
    """A scene with its own framing: the window already has the clip's
    size, so every pixel is the game's (no scaling, no crop). Portrait: the
    game draws itself on its side (ECHOES_PORTRAIT) and it is turned back."""
    turn = 'transpose=2,' if args.portrait else ''
    raw = Path(tempfile.gettempdir()) / f'{out.stem}_raw.mkv'
    src = (f'gfxcapture=hwnd={top}:capture_cursor=0:max_framerate=60,'
           'hwdownload,format=bgra')
    u.SetForegroundWindow(top)
    rec = subprocess.Popen(
        [ffmpeg(), '-y', '-loglevel', 'error', '-f', 'lavfi', '-i', src, '-vf',
         'fps=60,format=yuv444p', '-c:v', 'libx264', '-preset', 'ultrafast', '-crf', '6',
         str(raw)], stdin=subprocess.PIPE)
    t0 = time.time()
    time.sleep(1.2)
    Path(f'{scene}.go').write_text('go', encoding='utf-8')
    start = time.time()
    while time.time() - start < args.seconds + 0.5 and rec.poll() is None:
        if done.exists():
            break
        time.sleep(0.05)
    length = min(args.seconds, time.time() - start)
    try:
        rec.communicate(b'q', timeout=8)
    except subprocess.TimeoutExpired:
        # No new frame to wake the capture: the .mkv is good up to here.
        rec.kill()
        rec.wait()
    if not raw.exists() or raw.stat().st_size < 100_000:
        sys.exit('ffmpeg failed')
    cut = start - t0 - CAPTURE_LAG + args.skip
    length -= args.skip
    subprocess.run([ffmpeg(), '-y', '-loglevel', 'error', '-i', str(raw), '-ss', f'{cut:.3f}',
                    '-t', f'{length:.3f}', '-vf', f'crop=1920:1080:0:0,{turn}format=yuv420p',
                    '-c:v', 'libx264', '-preset', 'medium', '-crf', '14', '-r', '60',
                    str(out)], check=True)
    raw.unlink(missing_ok=True)
    add_sfx(out, sfx, start - CAPTURE_LAG + args.skip)
    print(out)


def add_sfx(out, log, t0):
    """Lays the game's own SFX (the tap log: epoch us, volume, file) under
    the clip at their times, as a stereo track; no music, no other app."""
    import numpy as np
    rate = 48000
    events = []
    if log.exists():
        for line in log.read_text(encoding='utf-8').splitlines():
            us, vol, path = line.split('\t', 2)
            t = int(us) / 1e6 - t0 - CAPTURE_LAG
            if t >= 0:
                events.append((t, float(vol), path))
    probe = subprocess.run([ffmpeg(), '-i', str(out)], capture_output=True, text=True).stderr
    hh, mm, ss = re.search(r'Duration: (\d+):(\d+):([\d.]+)', probe).groups()
    n = int((int(hh) * 3600 + int(mm) * 60 + float(ss)) * rate)
    mix = np.zeros((n, 2), np.float32)
    sounds = {}
    for t, vol, path in events:
        if path not in sounds:
            raw = subprocess.run([ffmpeg(), '-loglevel', 'error', '-i', path, '-f', 'f32le',
                                  '-ac', '2', '-ar', str(rate), '-'],
                                 capture_output=True, check=True).stdout
            sounds[path] = np.frombuffer(raw, np.float32).reshape(-1, 2)
        a = sounds[path]
        i = int(t * rate)
        if i >= n:
            continue
        k = min(len(a), n - i)
        mix[i:i + k] += a[:k] * vol
    np.clip(mix, -1, 1, out=mix)
    wav = out.with_name(out.stem + '_a.f32')
    wav.write_bytes(mix.tobytes())
    tmp = out.with_name(out.stem + '_a.mp4')
    subprocess.run([ffmpeg(), '-y', '-loglevel', 'error', '-i', str(out),
                    '-f', 'f32le', '-ar', str(rate), '-ac', '2', '-i', str(wav),
                    '-map', '0:v', '-map', '1:a', '-c:v', 'copy', '-c:a', 'aac',
                    '-b:a', '192k', str(tmp)], check=True)
    wav.unlink(missing_ok=True)
    tmp.replace(out)


def main():
    a = argparse.ArgumentParser()
    a.add_argument('scene')
    a.add_argument('seconds', type=float)
    a.add_argument('--vertical', action='store_true')
    a.add_argument('--portrait', action='store_true',
                   help='scenes with "scale": a real 1080x1920 layout')
    a.add_argument('--skip', type=float, default=0,
                   help='seconds to drop from the start (framed scenes)')
    a.add_argument('--name', help='output file name, without extension')
    a.add_argument('--fit', action='store_true',
                   help='vertical with the whole frame over a blurred fill '
                        '(battles: menu and both sides stay in)')
    a.add_argument('--out', default=str(OUT))
    a.add_argument('--exe', default=str(EXE))
    a.add_argument('--keep-open', action='store_true')
    args = a.parse_args()

    scene = SCENES / f'{args.scene}.json'
    if not scene.exists():
        sys.exit(f'no scene {scene}')
    ready = Path(f'{scene}.ready')
    ready.unlink(missing_ok=True)
    Path(f'{scene}.go').unlink(missing_ok=True)
    log = Path(f'{scene}.log')
    log.unlink(missing_ok=True)
    done = Path(f'{scene}.done')
    done.unlink(missing_ok=True)
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    stamp = f'{datetime.date.today():%Y%m%d}'
    out = out_dir / f'{args.name or f"echoes_{args.scene}_{stamp}"}.mp4'
    framed = '"scale"' in scene.read_text(encoding='utf-8')

    take_lock()
    game = None
    appdata = isolated_save()
    try:
        sfx = Path(f'{scene}.sfx')
        sfx.unlink(missing_ok=True)
        env = dict(os.environ, APPDATA=str(appdata), ECHOES_SCENE=str(scene), ECHOES_LANG='en',
                   ECHOES_SFX_LOG=str(sfx),
                   ECHOES_PORTRAIT='1' if args.portrait else '0',
                   ECHOES_CRISP='1' if framed else '0')
        game = subprocess.Popen([args.exe], env=env, cwd=str(Path(args.exe).parent))
        top, view = window()
        # The trailer build enters the world on its own with a scene.
        for _ in range(360):
            if framed:
                frame_window(top, 1920, 1080)
            if ready.exists():
                break
            time.sleep(0.25)
        else:
            sys.exit('the scene never became ready\n' +
                     (log.read_text(encoding='utf-8') if log.exists() else '(no scene log: '
                      'the world never loaded)'))
        if framed:
            record_framed(args, scene, top, sfx, done, out)
            return
        # Desktop capture: the game stays on top while it records, or any
        # window over it ends up in the clip.
        u.SetWindowPos(top, -1, 0, 0, 0, 0, 0x0001 | 0x0002)  # TOPMOST
        u.SetForegroundWindow(top)
        time.sleep(0.3)
        x, y, w, h = client_rect(top)
        w -= w % 2
        h -= h % 2
        vf = f'scale=1920:1080:flags=lanczos,format=yuv420p'
        # Windows Graphics Capture of the game window itself: another
        # window over it never ends up in the clip.
        src = (f'gfxcapture=hwnd={top}:capture_cursor=0:max_framerate=60,'
               'hwdownload,format=bgra')
        cmd = [ffmpeg(), '-y', '-loglevel', 'error', '-f', 'lavfi', '-i', src,
               '-t', str(args.seconds),
               '-vf', 'fps=60,' + vf, '-c:v', 'libx264', '-preset', 'fast', '-crf', '16',
               '-r', '60', str(out)]
        # Stops at the scene's end signal (a boss fight ends on its final
        # blow) or after the given seconds, whichever comes first.
        t0 = time.time()
        rec = subprocess.Popen(cmd, stdin=subprocess.PIPE)
        while rec.poll() is None:
            if done.exists():
                time.sleep(0.4)
                rec.communicate(b'q')
                break
            time.sleep(0.1)
        if rec.wait() not in (0, 255):
            sys.exit('ffmpeg failed')
        add_sfx(out, sfx, t0)
        print(out)
        if args.vertical:
            vout = out.with_name(out.stem + '_vertical.mp4')
            vf = ('split[a][b];[a]scale=-2:1920,crop=1080:1920,boxblur=20:2,'
                  'eq=brightness=-0.15[bg];[b]scale=1080:-2[fg];'
                  '[bg][fg]overlay=0:(H-h)/2,format=yuv420p') if args.fit else \
                'crop=608:1080:656:0,scale=1080:1920:flags=lanczos'
            subprocess.run([ffmpeg(), '-y', '-loglevel', 'error', '-i', str(out),
                            '-vf', vf, '-c:v', 'libx264', '-preset', 'fast', '-crf', '16',
                            '-c:a', 'copy', str(vout)],
                           check=True)
            print(vout)
    finally:
        ready.unlink(missing_ok=True)
        done.unlink(missing_ok=True)
        Path(f'{scene}.go').unlink(missing_ok=True)
        Path(f'{scene}.sfx').unlink(missing_ok=True)
        if game is not None and not args.keep_open:
            game.terminate()
            try:
                game.wait(10)
            except subprocess.TimeoutExpired:
                game.kill()
                game.wait(10)
        if not args.keep_open:
            shutil.rmtree(appdata, ignore_errors=True)
        if not args.keep_open:
            LOCK.unlink(missing_ok=True)


if __name__ == '__main__':
    main()
