import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import pilot


class Response:
    def __init__(self, lines):
        self.lines = lines
    def __enter__(self):
        return iter(self.lines)
    def __exit__(self, *args):
        pass


class PilotTest(unittest.TestCase):
    def test_request_uses_card_settings_and_budget(self):
        p = pilot.payload('m', 19)
        self.assertEqual((p['temperature'], p['top_p'], p['min_p'], p['top_k']), (1.0, 1.0, 0.005, 0))
        self.assertEqual((p['reasoning_effort'], p['max_tokens'], p['seed']), ('high', 16384, 19))
        self.assertIn('three paragraphs', p['messages'][0]['content'])

    def test_stream_captures_reasoning_and_done(self):
        events = [b'data: {"choices":[{"delta":{"reasoning_content":"thinking"}}]}\n',
                  b'data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\n', b'data: [DONE]\n']
        with tempfile.TemporaryDirectory() as d, patch.object(pilot, 'urlopen', return_value=Response(events)):
            path = Path(d) / 'out.json'
            result = pilot.capture('http://localhost', pilot.payload('m', 42), path, Path(d) / 'missing', 5)
            self.assertNotIn('error', result)
            self.assertIsNotNone(result['ttft_s'])
            self.assertTrue(json.loads(path.read_text())['samples'][0].get('error'))

    def test_interrupted_stream_is_saved_as_failure(self):
        with tempfile.TemporaryDirectory() as d, patch.object(pilot, 'urlopen', return_value=Response([])):
            path = Path(d) / 'out.json'
            result = pilot.capture('http://localhost', pilot.payload('m', 42), path, Path(d) / 'missing', 5)
            self.assertIn('without [DONE]', result['error'])
            self.assertIn('error', json.loads(path.read_text()))

    def test_missing_finish_reason_is_failure(self):
        with tempfile.TemporaryDirectory() as d, patch.object(pilot, 'urlopen', return_value=Response([b'data: [DONE]\n'])):
            result = pilot.capture('http://localhost', pilot.payload('m', 42), Path(d) / 'out.json', Path(d) / 'missing', 5)
            self.assertIn('without a finish reason', result['error'])


if __name__ == '__main__':
    unittest.main()
