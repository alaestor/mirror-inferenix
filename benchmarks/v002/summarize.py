#!/usr/bin/env python3
"""Summarize locally retained v002 sweep runs without copying generated text."""
import argparse
import hashlib
import json
from pathlib import Path


def summarize(folder):
    result = {'name': folder.name, 'host': folder.parent.name, 'runs': []}
    task = folder / 'task.json'
    if task.exists():
        result['task'] = json.loads(task.read_text())
    engine = folder / 'engine.json'
    if engine.exists():
        result['engine'] = json.loads(engine.read_text())
    failure = folder / 'failure.txt'
    if failure.exists():
        result['failure'] = failure.read_text().strip()
    telemetry = folder / 'telemetry.jsonl'
    if telemetry.exists():
        samples = [json.loads(line) for line in telemetry.read_text().splitlines()]
        result['peak_total_vram_bytes'] = max((s.get('vram_used_bytes', 0) for s in samples), default=0)
        result['telemetry_errors'] = sum('error' in s for s in samples)
    cgroup = folder / 'cgroup.txt'
    if cgroup.exists():
        result['cgroup'] = dict(line.split('=', 1) for line in cgroup.read_text().splitlines() if '=' in line)
    for phase in ('cold', 'warm1', 'warm2'):
        path = folder / f'{phase}.json'
        if not path.exists():
            continue
        data = json.loads(path.read_text())
        result['host'] = data.get('host') or result['host']
        events = data['events']
        content = ''.join((c.get('delta') or {}).get('content') or '' for e in events for c in e.get('choices', []))
        last = events[-1] if events else {}
        choices = last.get('choices') or [{}]
        result['runs'].append({'phase': phase, 'request': data['request'], 'error': data.get('error'),
            'elapsed_s': data['elapsed_s'], 'ttft_s': data['ttft_s'], 'finish_reason': choices[0].get('finish_reason'),
            'usage': last.get('usage'), 'timings': last.get('timings'), 'output_characters': len(content),
            'contains_code_fence': '```' in content, 'output_sha256': hashlib.sha256(content.encode()).hexdigest(),
            'raw_path': str(path)})
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('inputs', nargs='+', type=Path, help='Directories containing one directory per server start')
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    starts = [summarize(p) for root in args.inputs for p in sorted(root.iterdir()) if p.is_dir() and (p / 'task.json').exists()]
    args.output.write_text(json.dumps({'protocol': 'v002 short-code sweep', 'starts': starts}, indent=2) + '\n')


if __name__ == '__main__':
    main()
