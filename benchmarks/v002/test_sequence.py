import unittest
import sequence


class SequenceTest(unittest.TestCase):
    def test_family_settings_and_fixed_prompt(self):
        nc = sequence.request('m', 'nemochonknano', 42)
        q4 = sequence.request('m', 'qwen4', 42)
        q38 = sequence.request('m', 'qwen38', 42)
        for req in (nc, q4, q38):
            self.assertEqual(req['messages'], nc['messages'])
            self.assertEqual(req['max_tokens'], 16384)
            self.assertEqual(req['temperature'], 1.0)
            self.assertEqual(req['seed'], 42)
        self.assertEqual((nc['top_p'], nc['min_p'], nc['reasoning_effort']), (1.0, 0.005, 'high'))
        self.assertEqual((q4['top_p'], q4['top_k'], q4['chat_template_kwargs']['reasoning_effort']), (0.95, 20, 'high'))
        self.assertEqual(q38['chat_template_kwargs']['reasoning_effort'], 'xhigh')

    def test_unknown_family_fails_closed(self):
        with self.assertRaises(ValueError):
            sequence.request('m', 'unsupported', 42)

    def test_reasoning_override(self):
        req = sequence.request('m', 'qwen4', 42, 'xhigh')
        self.assertEqual(req['chat_template_kwargs']['reasoning_effort'], 'xhigh')


if __name__ == '__main__':
    unittest.main()
