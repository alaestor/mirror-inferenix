"""Guard the fixed benchmark requests against accidental protocol drift."""

import unittest

from strata_baseline import DECODE_PROMPT, NEEDLE, NEEDLE_PROMPT, QWEN38_DECODE_PROMPT, decode_request, needle_request


class ProtocolTest(unittest.TestCase):
    def test_decode_arms_are_distinct_and_fixed(self):
        qwen4 = decode_request("example", 1024)
        qwen38 = decode_request("example", 1024, "qwen38-v1")
        self.assertEqual(qwen4["messages"][0]["content"], DECODE_PROMPT)
        self.assertEqual(qwen38["messages"][0]["content"], QWEN38_DECODE_PROMPT)
        for request in (qwen4, qwen38):
            self.assertEqual(request["max_tokens"], 1024)
            self.assertEqual(request["temperature"], 0)
            self.assertEqual(request["chat_template_kwargs"], {"reasoning_effort": "low"})

    def test_needle_is_unique_and_non_reasoning(self):
        request = needle_request("example")
        self.assertEqual(NEEDLE_PROMPT.count(NEEDLE), 1)
        self.assertEqual(request["max_tokens"], 32)
        self.assertEqual(request["chat_template_kwargs"], {"reasoning_effort": "off"})

    def test_unknown_protocol_fails_closed(self):
        with self.assertRaises(ValueError):
            decode_request("example", 1024, "unknown")


if __name__ == "__main__":
    unittest.main()
