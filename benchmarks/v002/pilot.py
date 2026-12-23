#!/usr/bin/env python3
"""Capture a single short-prompt v002 development pilot; not a full v002 run."""
import argparse
import json
import platform
import threading
import time
from pathlib import Path
from urllib.request import Request, urlopen

PROMPT = 'Write an efficient producer-consumer example in Rust and explain it in three paragraphs at most.'


def payload(model, seed):
    return {'model': model, 'messages': [{'role': 'user', 'content': PROMPT}],
            'temperature': 1.0, 'top_p': 1.0, 'min_p': 0.005, 'top_k': 0,
            'seed': seed, 'reasoning_effort': 'high', 'max_tokens': 16384,
            'stream': True}


def sample_memory(gpu_path, stop, samples, interval=0.5):
    while True:
        try:
            used = int(gpu_path.read_text())
            meminfo = Path('/proc/meminfo').read_text().splitlines()
            available = int(next(x.split()[1] for x in meminfo if x.startswith('MemAvailable:'))) * 1024
            samples.append({'monotonic_s': time.monotonic(), 'vram_used_bytes': used, 'mem_available_bytes': available})
        except (OSError, ValueError, StopIteration) as error:
            samples.append({'monotonic_s': time.monotonic(), 'error': str(error)})
        if stop.wait(interval):
            break


def capture(base, request, output, gpu_path, timeout):
    samples, events = [], []
    stopped = threading.Event()
    thread = threading.Thread(target=sample_memory, args=(gpu_path, stopped, samples), daemon=True)
    started = time.monotonic()
    result = {'request': request, 'host': platform.node(), 'started_unix_s': time.time(),
              'started_monotonic_s': started,
              'telemetry_interval_s': 0.5, 'events': events, 'samples': samples, 'ttft_s': None}
    thread.start()
    try:
        http = Request(base.rstrip('/') + '/v1/chat/completions',
                       data=json.dumps(request).encode(), headers={'Content-Type': 'application/json'})
        with urlopen(http, timeout=timeout) as response:
            done = False
            finish_reason = None
            for raw in response:
                line = raw.decode('utf-8').strip()
                if not line.startswith('data:'):
                    continue
                data = line[5:].strip()
                if data == '[DONE]':
                    done = True
                    break
                event = json.loads(data)
                events.append(event)
                choices = event.get('choices') or []
                if choices and choices[0].get('finish_reason'):
                    finish_reason = choices[0]['finish_reason']
                delta = choices[0].get('delta', {}) if choices else {}
                if result['ttft_s'] is None and (delta.get('content') or delta.get('reasoning_content') or delta.get('reasoning')):
                    result['ttft_s'] = time.monotonic() - started
            if not done:
                raise RuntimeError('stream ended without [DONE]')
            if finish_reason is None:
                raise RuntimeError('stream ended without a finish reason')
    except Exception as error:
        result['error'] = repr(error)
    finally:
        stopped.set()
        thread.join()
        result['elapsed_s'] = time.monotonic() - started
        output.write_text(json.dumps(result, indent=2) + '\n')
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--base-url', default='http://127.0.0.1:18080')
    parser.add_argument('--model', required=True)
    parser.add_argument('--seed', type=int, default=42)
    parser.add_argument('--gpu-vram-used', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--timeout', type=float, default=3600)
    args = parser.parse_args()
    if args.output.exists():
        parser.error('output must not exist')
    result = capture(args.base_url, payload(args.model, args.seed), args.output, args.gpu_vram_used, args.timeout)
    print(json.dumps({'output': str(args.output), 'elapsed_s': result['elapsed_s'], 'ttft_s': result['ttft_s'], 'error': result.get('error')}), flush=True)
    if 'error' in result:
        raise SystemExit(1)

if __name__ == '__main__':
    main()
