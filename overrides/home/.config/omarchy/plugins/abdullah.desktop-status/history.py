import html
import json
import re
from pathlib import Path


def read_history(directory):
    rows = []
    seen = set()
    for name in ['live.json', 'history.json']:
        path = directory / name
        if not path.exists():
            continue
        if path.stat().st_size > 8 * 1024 * 1024:
            raise ValueError('Notification store exceeds the display limit')
        records = json.loads(path.read_text())
        if not isinstance(records, list):
            raise ValueError('Unsupported notification history format')
        for entry in records:
            if not isinstance(entry, dict):
                continue
            key = str(entry.get('key', ''))
            if key and key in seen:
                continue
            seen.add(key)
            rows.append({
                'app': str(entry.get('app') or 'Notification')[:160],
                'summary': str(entry.get('summary') or '')[:1000],
                'body': html.unescape(re.sub(r'<[^>]*>', '', str(entry.get('body') or '')))[:4000],
                'timestamp': float(entry.get('ts') or 0) * 1000,
            })
    return sorted(rows, key=lambda row: row['timestamp'], reverse=True)[:200]


if __name__ == '__main__':
    try:
        print(json.dumps({'entries': read_history(Path.home() / '.local/state/omarchy/notifications'), 'error': ''}))
    except (OSError, ValueError, TypeError):
        print(json.dumps({'entries': [], 'error': 'Notification history could not be read. Try refreshing.'}))
