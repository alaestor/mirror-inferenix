import json
import tempfile
import unittest
from pathlib import Path
import summarize


class SummarizeTest(unittest.TestCase):
    def test_failed_start_is_preserved(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp) / 'failed'
            folder.mkdir()
            (folder / 'task.json').write_text('{"family":"qwen4"}')
            (folder / 'failure.txt').write_text('server failed')
            (folder / 'telemetry.jsonl').write_text('{"vram_used_bytes":100}\n{"error":"unavailable"}\n')
            result = summarize.summarize(folder)
            self.assertEqual(result['failure'], 'server failed')
            self.assertEqual(result['peak_total_vram_bytes'], 100)
            self.assertEqual(result['telemetry_errors'], 1)
            self.assertEqual(result['runs'], [])

    def test_completed_output_is_hashed_not_stored(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            d = {'request': {}, 'elapsed_s': 1, 'ttft_s': .1, 'events': [
                {'choices': [{'delta': {'content': '```rust\nsecret\n```'}}]},
                {'choices': [{'delta': {}, 'finish_reason': 'stop'}], 'usage': {'completion_tokens': 2}}]}
            (folder / 'cold.json').write_text(json.dumps(d))
            run = summarize.summarize(folder)['runs'][0]
            self.assertTrue(run['contains_code_fence'])
            self.assertEqual(run['finish_reason'], 'stop')
            self.assertNotIn('secret', json.dumps(run))


if __name__ == '__main__':
    unittest.main()
