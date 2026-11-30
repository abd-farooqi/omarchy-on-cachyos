#!/usr/bin/env python3
"""Report keyboard activity to the overlay over stdout.

Lines written:
  key <code>     a key shown on the overlay was pressed (evdev code)
  activity       any other key was pressed
  shift 0|1      Shift is now released/held on any keyboard
  altgr 0|1      AltGr (right Alt) is now released/held on any keyboard

Only overlay key codes leave this process, and only to the shell that started
it. Nothing is written to disk. Reading /dev/input needs the `input` group.
"""

import glob
import json
import os
import struct
import sys
import threading
import time

EVENT_FORMAT = "llHHi"
EVENT_SIZE = struct.calcsize(EVENT_FORMAT)
EV_KEY = 1
EV_REP_BIT = 1 << 0x14
PRESS, REPEAT = 1, 2
MODIFIERS = {42: "shift", 54: "shift", 100: "altgr"}
HERE = os.path.dirname(os.path.abspath(__file__))

with open(os.path.join(HERE, "layouts.json"), encoding="utf-8") as handle:
    OVERLAY_CODES = {key["code"] for key in json.load(handle)["keys"]}

lock = threading.Lock()
held = {"shift": set(), "altgr": set()}
watched = set()


def emit(line):
    sys.stdout.write(line + "\n")
    sys.stdout.flush()


def set_modifier(name, key, down):
    with lock:
        before = bool(held[name])
        (held[name].add if down else held[name].discard)(key)
        after = bool(held[name])
    if before != after:
        emit(f"{name} {int(after)}")


def keyboard_paths():
    """Devices with autorepeat are keyboards; mice and touchpads have none."""
    paths = []
    for ev_path in glob.glob("/sys/class/input/event*/device/capabilities/ev"):
        try:
            with open(ev_path, encoding="ascii") as handle:
                caps = int(handle.read().strip(), 16)
        except (OSError, ValueError):
            continue
        if caps & EV_REP_BIT:
            paths.append("/dev/input/" + ev_path.split("/")[4])
    return paths


def watch(path):
    try:
        handle = open(path, "rb", buffering=0)
    except OSError:
        with lock:
            watched.discard(path)
        return
    try:
        with handle:
            while True:
                data = handle.read(EVENT_SIZE)
                if len(data) != EVENT_SIZE:
                    return
                _, _, event_type, code, value = struct.unpack(EVENT_FORMAT, data)
                if event_type != EV_KEY:
                    continue
                if code in MODIFIERS:
                    set_modifier(MODIFIERS[code], (path, code), value != 0)
                elif value == PRESS or value == REPEAT:
                    emit(f"key {code}" if code in OVERLAY_CODES else "activity")
    except OSError:
        pass
    finally:
        for name in held:
            for key in [k for k in held[name] if k[0] == path]:
                set_modifier(name, key, False)
        with lock:
            watched.discard(path)


def main():
    readable = None
    while True:
        for path in keyboard_paths():
            with lock:
                if path in watched:
                    continue
                watched.add(path)
            threading.Thread(target=watch, args=(path,), daemon=True).start()
        time.sleep(0.5)
        with lock:
            now_readable = bool(watched)
        if now_readable != readable:
            readable = now_readable
            emit("access " + ("1" if readable else "0"))
        time.sleep(4.5)


if __name__ == "__main__":
    try:
        main()
    except (BrokenPipeError, KeyboardInterrupt):
        pass
