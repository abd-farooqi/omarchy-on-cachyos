import argparse
import json
import os
import shutil
import subprocess
import time
from pathlib import Path

CACHE = Path.home() / '.cache/omarchy-system-health/status.json'


def updates(command, success_codes):
    try:
        result = subprocess.run(command, capture_output=True, text=True, timeout=120)
        empty_aur = command == ['yay', '-Qua'] and result.returncode == 1 and not result.stdout.strip() and not result.stderr.strip()
        if result.returncode not in success_codes and not empty_aur:
            return {'packages': None, 'error': 'Check failed; try again when online'}
        packages = [line.strip() for line in result.stdout.splitlines() if ' -> ' in line]
        return {'packages': packages[:200], 'error': '', 'count': len(packages)}
    except (OSError, subprocess.TimeoutExpired):
        return {'packages': None, 'error': 'Check unavailable or timed out'}


def storage(paths):
    rows = []
    devices = set()
    for path in paths:
        try:
            device = os.statvfs(path).f_fsid
            if device in devices:
                continue
            devices.add(device)
            disk = shutil.disk_usage(path)
            minimum = 10 * 1024 ** 3 if str(path) in ['/', str(Path.home())] else 100 * 1024 ** 2
            rows.append({'path': str(path), 'total': disk.total, 'used': disk.used,
                         'free': disk.free, 'percent': disk.used / disk.total,
                         'low': disk.free < minimum})
        except OSError:
            continue
    return rows


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    try:
        state = json.loads(CACHE.read_text())
    except (OSError, ValueError):
        state = {'checkedAt': 0, 'repo': {'packages': None, 'error': ''},
                 'aur': {'packages': None, 'error': ''}}
    if args.check:
        state = {'checkedAt': time.time(), 'repo': updates(['checkupdates'], {0, 2}),
                 'aur': updates(['yay', '-Qua'], {0})}
        CACHE.parent.mkdir(parents=True, exist_ok=True)
        temporary = CACHE.with_suffix('.tmp')
        temporary.write_text(json.dumps(state))
        temporary.replace(CACHE)
    state['disks'] = storage(['/', str(Path.home()), '/boot', '/boot/efi'])
    state['lowSpace'] = any(row['low'] for row in state['disks'])
    state['pending'] = sum(source.get('count', 0) for source in [state['repo'], state['aur']])
    print(json.dumps(state))


if __name__ == '__main__':
    main()
