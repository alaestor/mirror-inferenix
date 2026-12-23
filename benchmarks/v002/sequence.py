#!/usr/bin/env python3
"""Capture a v002 agentic-code cold/warm/warm sequence on a fresh server."""
import argparse
import json
import sys
from pathlib import Path

from pilot import PROMPT, capture


def request(model, family, seed, reasoning_effort=None):
    base = {'model': model, 'messages': [{'role': 'user', 'content': PROMPT}],
            'temperature': 1.0, 'seed': seed, 'max_tokens': 16384, 'stream': True}
    if family == 'nemochonknano':
        base.update(top_p=1.0, min_p=0.005, top_k=0, reasoning_effort='high')
    elif family in ('qwen4', 'qwen38'):
        effort = 'high' if family == 'qwen4' else 'xhigh'
        base.update(top_p=0.95, min_p=0.0, top_k=20, presence_penalty=0.0,
                    repetition_penalty=1.0, chat_template_kwargs={'reasoning_effort': effort})
    else:
        raise ValueError(f'unsupported family: {family}')
    if reasoning_effort:
        if family == 'nemochonknano':
            base['reasoning_effort'] = reasoning_effort
        else:
            base['chat_template_kwargs']['reasoning_effort'] = reasoning_effort
    return base


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--base-url', default='http://127.0.0.1:18080')
    parser.add_argument('--model', required=True)
    parser.add_argument('--family', choices=('qwen4', 'qwen38', 'nemochonknano'), required=True)
    parser.add_argument('--seed', type=int, default=42)
    parser.add_argument('--reasoning-effort', choices=('high', 'xhigh'))
    parser.add_argument('--gpu-vram-used', type=Path, required=True)
    parser.add_argument('--output-dir', type=Path, required=True)
    parser.add_argument('--timeout', type=float, default=3600)
    args = parser.parse_args()
    args.output_dir.mkdir(parents=True, exist_ok=False)
    req = request(args.model, args.family, args.seed, args.reasoning_effort)
    for name in ('cold', 'warm1', 'warm2'):
        result = capture(args.base_url, req, args.output_dir / f'{name}.json', args.gpu_vram_used, args.timeout)
        print(json.dumps({'phase': name, 'elapsed_s': result['elapsed_s'], 'ttft_s': result['ttft_s'],
                          'error': result.get('error')}), flush=True)
        if 'error' in result:
            return 1
    return 0

if __name__ == '__main__':
    sys.exit(main())
