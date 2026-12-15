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
import ctypes
import ctypes.wintypes as wt
import datetime
import os
import subprocess
import sys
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


def main():
    a = argparse.ArgumentParser()
    a.add_argument('scene')
    a.add_argument('seconds', type=float)
    a.add_argument('--vertical', action='store_true')
    a.add_argument('--out', default=str(OUT))
    a.add_argument('--exe', default=str(EXE))
    a.add_argument('--keep-open', action='store_true')
    args = a.parse_args()

    scene = SCENES / f'{args.scene}.json'
    if not scene.exists():
        sys.exit(f'no scene {scene}')
    ready = Path(f'{scene}.ready')
    ready.unlink(missing_ok=True)
    log = Path(f'{scene}.log')
    log.unlink(missing_ok=True)
    done = Path(f'{scene}.done')
    done.unlink(missing_ok=True)
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    stamp = f'{datetime.date.today():%Y%m%d}'
    out = out_dir / f'echoes_{args.scene}_{stamp}.mp4'

    take_lock()
    game = None
    try:
        env = dict(os.environ, ECHOES_SCENE=str(scene), ECHOES_LANG='en')
        game = subprocess.Popen([args.exe], env=env, cwd=str(Path(args.exe).parent))
        top, view = window()
        # The trailer build enters the world on its own with a scene.
        for _ in range(360):
            if ready.exists():
                break
            time.sleep(0.25)
        else:
            sys.exit('the scene never became ready\n' +
                     (log.read_text(encoding='utf-8') if log.exists() else '(no scene log: '
                      'the world never loaded)'))
        # Desktop capture: the game stays on top while it records, or any
        # window over it ends up in the clip.
        u.SetWindowPos(top, -1, 0, 0, 0, 0, 0x0001 | 0x0002)  # TOPMOST
        u.SetForegroundWindow(top)
        time.sleep(0.3)
        x, y, w, h = client_rect(top)
        w -= w % 2
        h -= h % 2
        vf = f'scale=1920:1080:flags=lanczos,format=yuv420p'
        cmd = [ffmpeg(), '-y', '-loglevel', 'error', '-f', 'gdigrab', '-framerate', '60',
               '-offset_x', str(x), '-offset_y', str(y), '-video_size', f'{w}x{h}',
               '-draw_mouse', '0', '-t', str(args.seconds), '-i', 'desktop',
               '-vf', vf, '-c:v', 'libx264', '-preset', 'fast', '-crf', '16', '-r', '60',
               str(out)]
        # Stops at the scene's end signal (a boss fight ends on its final
        # blow) or after the given seconds, whichever comes first.
        rec = subprocess.Popen(cmd, stdin=subprocess.PIPE)
        while rec.poll() is None:
            if done.exists():
                time.sleep(0.4)
                rec.communicate(b'q')
                break
            time.sleep(0.1)
        if rec.wait() not in (0, 255):
            sys.exit('ffmpeg failed')
        print(out)
        if args.vertical:
            vout = out.with_name(out.stem + '_vertical.mp4')
            subprocess.run([ffmpeg(), '-y', '-loglevel', 'error', '-i', str(out),
                            '-vf', 'crop=608:1080:656:0,scale=1080:1920:flags=lanczos',
                            '-c:v', 'libx264', '-preset', 'fast', '-crf', '16', str(vout)],
                           check=True)
            print(vout)
    finally:
        ready.unlink(missing_ok=True)
        done.unlink(missing_ok=True)
        if game is not None and not args.keep_open:
            game.terminate()
            try:
                game.wait(10)
            except subprocess.TimeoutExpired:
                game.kill()
        if not args.keep_open:
            LOCK.unlink(missing_ok=True)


if __name__ == '__main__':
    main()
