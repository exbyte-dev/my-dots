#!/usr/bin/env python3
"""[rice-recovery] Mic listener for "Nearby music" (NearbyMusic.qml). It's long-running:
NearbyMusic starts it while the feature is on and stops it when off or paused.

It keeps the last 12 s of mic audio in memory and:
  - on a "check" line on stdin, sends Shazam the last 8 s (songrec, one request) and prints
        match {"clipEnd": <epoch ms>, "clipSecs": <s>, "result": <songrec JSON>}
        miss          (the clip was about as quiet as the room gets)
        miss sound    (there was sound, just nothing Shazam knows: talk, an unknown song)
    (waits until it has heard 6 s first; 4 s clips didn't match through this mic)
  - prints "sound" when it gets loud after being quiet (music starting in a quiet room, the next
    song after the gap between songs), so NearbyMusic can check right away. Level only.
  - prints "ready" once audio comes in.
  exit 1: can't record (no mic / source gone), exit 3: songrec missing. Exits when stdin closes.

Why a rolling buffer: a fresh `songrec recognize` from the mic starts with an empty window and
asks Shazam every few seconds until it has heard enough (~10 s and 3 requests here). A clip of
audio that's already been heard matches with one request in ~2.5 s.

The stream sets node.dont-move, so EasyEffects can't move it onto its RNNoise source, which mutes
music. Clips are written to $XDG_RUNTIME_DIR (RAM) and deleted right after the request.
  nearby-listen.py [-s input|monitor] [-d SOURCE] [--debug]
Source of truth: ~/.local/share/ii-overlay/music/nearby-listen.py
"""
import argparse
import collections
import json
import math
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
import wave
from array import array

RATE = 16000
FRAME_BYTES = RATE // 10 * 2  # 100 ms of s16 mono
BUFFER_FRAMES = 120           # keep 12 s
CLIP_FRAMES = 80              # send Shazam the last 8 s
MIN_CLIP_FRAMES = 60          # ...once at least 6 s have been heard
LOUD_FRAMES = 10              # "loud": nearly all of the last 1 s is at least this level
QUIET_FRAMES = 90             # "quiet": 10th percentile of the 9 s before that
RISE_DB = 10.0                # loud this far above quiet = "a sound started"
MIN_HISTORY = 20              # 2 s of levels before "sound" can fire
SOUND_DB = 10.0               # a clip whose median is this far above the room's floor "has sound",
LOUD_DBFS = -35.0             # ...or this loud anyway (the floor is only right after a quiet moment)
FLOOR_SECONDS = 300           # the room's floor: quietest second of the last 5 min
STALL_S = 3.0                 # no audio this long: restart the recorder
DEVICE_POLL_S = 10.0          # follow changes of the default source

out_lock = threading.Lock()
lock = threading.Lock()       # guards the state below
frames = collections.deque(maxlen=BUFFER_FRAMES)  # (pcm bytes, level dB) per 100 ms
second_lows = collections.deque(maxlen=FLOOR_SECONDS)  # 10th-percentile level of each second
last_frame_at = 0.0
last_frame_at_mono = [0.0]    # monotonic time of the last frame, for the watchdog
want_check = False
recognizing = False
children = {}                 # "rec" / "songrec" -> Popen, so a stop can kill them
clips = set()                 # clip files on disk right now, so a stop can delete them
CLIP_DIR = os.environ.get("XDG_RUNTIME_DIR") or tempfile.gettempdir()
CLIP_PREFIX = "ii-nearby-"    # ii-nearby-<pid>-<random>.wav
args = None


def say(line):
    with out_lock:
        try:
            sys.stdout.write(line + "\n")
            sys.stdout.flush()
        except BrokenPipeError:
            shutdown(0)


def shutdown(code):
    for proc in list(children.values()):
        try:
            proc.kill()
        except OSError:
            pass
    for path in list(clips):
        try:
            os.unlink(path)
        except OSError:
            pass
    os._exit(code)


def remove_stale_clips():
    """Clips left by a listener that was killed mid-request (SIGKILL can't be cleaned up after)."""
    for name in os.listdir(CLIP_DIR):
        if not (name.startswith(CLIP_PREFIX) and name.endswith(".wav")):
            continue
        pid = name[len(CLIP_PREFIX):].split("-")[0]
        try:
            if pid.isdigit():
                os.kill(int(pid), 0)
                continue  # its listener is still running
        except ProcessLookupError:
            pass
        except PermissionError:
            continue
        try:
            os.unlink(os.path.join(CLIP_DIR, name))
        except OSError:
            pass


def pactl(*cmd):
    try:
        return subprocess.run(["pactl", *cmd], capture_output=True, text=True, timeout=5).stdout
    except (OSError, subprocess.SubprocessError):
        return ""


def resolve_device():
    if args.device:
        return args.device
    if args.source == "monitor":
        sink = pactl("get-default-sink").strip()
        return sink + ".monitor" if sink else ""
    return pactl("get-default-source").strip()


def source_exists(name):
    return bool(name) and any(line.split("\t")[1:2] == [name] for line in pactl("list", "short", "sources").splitlines())


def level_db(buf):
    a = array("h", buf)
    n = len(a)
    mean = sum(a) / n
    var = max(sum(x * x for x in a) / n - mean * mean, 0.0)
    return 20.0 * math.log10(max(math.sqrt(var) / 32768.0, 1e-5))  # floor at -100 dBFS


def pct(values, p):
    s = sorted(values)
    return s[int(p * (len(s) - 1))]


def recognize(pcm, clip_end_ms, clip_secs, has_sound):
    global recognizing
    path = None
    try:
        fd, path = tempfile.mkstemp(prefix=f"{CLIP_PREFIX}{os.getpid()}-", suffix=".wav", dir=CLIP_DIR)
        clips.add(path)
        with os.fdopen(fd, "wb") as f, wave.open(f, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(pcm)
        proc = subprocess.Popen(["songrec", "recognize", path, "--json"],
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
        children["songrec"] = proc
        try:
            text, _ = proc.communicate(timeout=20)
        except subprocess.TimeoutExpired:
            proc.kill()
            text = ""
        children.pop("songrec", None)
        start = text.find("{")
        if start >= 0:
            try:
                obj, _ = json.JSONDecoder().raw_decode(text[start:])
            except ValueError:
                obj = None
            if obj and obj.get("matches"):
                say("match " + json.dumps({"clipEnd": clip_end_ms, "clipSecs": clip_secs, "result": obj},
                                          separators=(",", ":")))
                return
        say("miss sound" if has_sound else "miss")
    except OSError:
        say("miss")
    finally:
        if path:
            try:
                os.unlink(path)
            except OSError:
                pass
            clips.discard(path)
        with lock:
            recognizing = False


def has_sound_level(clip_median):
    return clip_median >= LOUD_DBFS or (len(second_lows) >= 5 and clip_median >= min(second_lows) + SOUND_DB)


def maybe_start_check():
    """Called with `lock` held, after each new frame."""
    global want_check, recognizing
    if not want_check or recognizing or len(frames) < MIN_CLIP_FRAMES:
        return
    want_check = False
    recognizing = True
    clip = list(frames)[-CLIP_FRAMES:]
    has_sound = has_sound_level(pct([lvl for _, lvl in clip], 0.5))
    threading.Thread(target=recognize, daemon=True,
                     args=(b"".join(buf for buf, _ in clip), int(last_frame_at * 1000), len(clip) / 10,
                           has_sound)).start()


def read_commands():
    global want_check
    for line in sys.stdin:
        if line.strip() == "check":
            with lock:
                want_check = True
    shutdown(0)  # stdin closed: the shell is gone


def watchdog(state):
    """Restart the recorder if audio stalls or the default source changes."""
    next_poll = time.monotonic() + DEVICE_POLL_S
    while True:
        time.sleep(1)
        rec = children.get("rec")
        if rec is None:
            continue
        if time.monotonic() - max(last_frame_at_mono[0], state["started"]) > STALL_S:
            rec.kill()
        elif not args.device and time.monotonic() >= next_poll:
            next_poll = time.monotonic() + DEVICE_POLL_S
            if resolve_device() != state["device"]:
                rec.kill()


def main():
    global args, last_frame_at
    ap = argparse.ArgumentParser()
    ap.add_argument("-s", "--source", choices=("input", "monitor"), default="input")
    ap.add_argument("-d", "--device", default="", help="explicit source name (overrides -s)")
    ap.add_argument("--debug", action="store_true", help="print levels to stderr")
    args = ap.parse_args()

    for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(sig, lambda *_: shutdown(143))
    if not shutil.which("songrec"):
        sys.exit(3)
    if not shutil.which("pw-record"):
        sys.exit(1)
    remove_stale_clips()

    threading.Thread(target=read_commands, daemon=True).start()
    state = {"device": "", "started": time.monotonic()}
    threading.Thread(target=watchdog, args=(state,), daemon=True).start()

    ready = False
    restarts = collections.deque(maxlen=5)
    while True:
        device = resolve_device()
        if not source_exists(device):
            shutdown(1)
        restarts.append(time.monotonic())
        if len(restarts) == restarts.maxlen and restarts[-1] - restarts[0] < 60:
            shutdown(1)  # keeps failing
        state["device"] = device
        state["started"] = time.monotonic()
        rec = subprocess.Popen(
            ["pw-record", "--raw", "--target", device, "--rate", str(RATE), "--channels", "1",
             "--format", "s16", "--latency", "100ms",
             "-P", '{ node.name = "nearby-music", node.dont-move = true, '
                   'node.description = "Nearby music" }', "-"],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        children["rec"] = rec
        with lock:
            frames.clear()
        levels = []
        this_second = []
        while True:
            buf = rec.stdout.read(FRAME_BYTES)
            if len(buf) < FRAME_BYTES:
                break  # recorder died or was restarted by the watchdog
            now = time.time()
            last_frame_at_mono[0] = time.monotonic()
            lvl = level_db(buf)
            this_second.append(lvl)
            if len(this_second) == 10:
                second_lows.append(pct(this_second, 0.1))
                this_second = []
                if args.debug:
                    with lock:
                        clip_median = pct([l for _, l in list(frames)[-CLIP_FRAMES:]], 0.5)
                    print(f"[second] clip median {clip_median:6.1f} dB, room floor {min(second_lows):6.1f} dB"
                          f" -> {'sound' if has_sound_level(clip_median) else 'quiet'}",
                          file=sys.stderr, flush=True)
            with lock:
                frames.append((buf, lvl))
                last_frame_at = now
                maybe_start_check()
            if not ready:
                ready = True
                say("ready")

            levels.append(lvl)
            del levels[:-(QUIET_FRAMES + LOUD_FRAMES)]
            if len(levels) < MIN_HISTORY:
                continue
            loud = pct(levels[-LOUD_FRAMES:], 0.2)
            quiet = pct(levels[:-LOUD_FRAMES], 0.1)
            if loud - quiet >= RISE_DB:
                say("sound")
                levels.clear()  # one event per onset: it has to get quiet again first
        children.pop("rec", None)
        try:
            rec.kill()
            rec.wait(timeout=2)
        except (OSError, subprocess.TimeoutExpired):
            pass
        time.sleep(0.5)


if __name__ == "__main__":
    main()
