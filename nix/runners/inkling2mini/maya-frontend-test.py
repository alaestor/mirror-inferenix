"""Regression checks for inferenix's patched Maya Inkling-2-Mini frontend."""
from __future__ import annotations

import unittest
from pathlib import Path

from serve import frontend, server
import maya_quants


class InklingFrontendPatchTests(unittest.TestCase):
    def setUp(self):
        self.root = Path(frontend.__file__).resolve().parents[1]
        self.tpl = frontend.ChatTemplate(self.root / "tools" / "ik2" / "chat_template.jinja")
        self.assertTrue(self.tpl.inkling)

    def test_anthropic_tool_result_keeps_tool_name(self):
        req = {
            "system": "Be terse.",
            "tools": [
                {
                    "name": "Bash",
                    "description": "Run shell commands",
                    "input_schema": {"type": "object", "properties": {"command": {"type": "string"}}},
                },
            ],
            "messages": [
                {"role": "user", "content": "Inspect foo.txt"},
                {
                    "role": "assistant",
                    "content": [
                        {"type": "thinking", "thinking": "Read it."},
                        {"type": "tool_use", "id": "toolu_01", "name": "Bash", "input": {"command": "cat foo.txt"}},
                    ],
                },
                {
                    "role": "user",
                    "content": [
                        {"type": "tool_result", "tool_use_id": "toolu_01", "content": "ok\n"},
                    ],
                },
            ],
        }
        msgs, tools, kw = frontend.anthropic_to_messages(req, inkling=True)
        out = self.tpl.render(msgs, tools, **kw)
        self.assertIn("<|message_tool|>Bash<|content_text|>ok\n<|end_message|>", out)
        self.assertNotIn("<|message_tool|><|content_text|>", out)

    def test_openai_tool_result_keeps_tool_name_by_id_and_by_name(self):
        tools_spec = [
            {
                "type": "function",
                "function": {
                    "name": "Edit",
                    "description": "Edit a file",
                    "parameters": {"type": "object", "properties": {"path": {"type": "string"}}},
                },
            },
        ]
        # Via tool_call_id lookup
        req_id = {
            "tools": tools_spec,
            "messages": [
                {"role": "user", "content": "Edit a.md"},
                {
                    "role": "assistant",
                    "content": "",
                    "tool_calls": [
                        {"id": "call_1", "type": "function", "function": {"name": "Edit", "arguments": '{"path":"a.md"}'}}
                    ],
                },
                {"role": "tool", "tool_call_id": "call_1", "content": "updated"},
            ],
            "chat_template_kwargs": {"clear_thinking": True},
        }
        msgs, tools, kw = frontend.openai_to_messages(req_id, inkling=True)
        self.assertNotIn("clear_thinking", kw)
        out = self.tpl.render(msgs, tools, **kw)
        self.assertIn("<|message_tool|>Edit<|content_text|>updated<|end_message|>", out)

        # Via explicit tool message name without tool_call_id
        req_name = {
            "tools": tools_spec,
            "messages": [
                {"role": "user", "content": "Edit a.md"},
                {
                    "role": "assistant",
                    "content": "",
                    "tool_calls": [
                        {"type": "function", "function": {"name": "Edit", "arguments": '{"path":"a.md"}'}}
                    ],
                },
                {"role": "tool", "name": "Edit", "content": "updated"},
            ],
        }
        msgs2, tools2, kw2 = frontend.openai_to_messages(req_name, inkling=True)
        out2 = self.tpl.render(msgs2, tools2, **kw2)
        self.assertIn("<|message_tool|>Edit<|content_text|>updated<|end_message|>", out2)

    def test_ik2_sampling_defaults_and_top_k(self):
        sampling, effort = maya_quants.model_defaults({"exe": "/nix/store/fake/bin/maya-ik2", "args": []})
        self.assertEqual(sampling, {"temperature": 1.0, "top_p": 1.0})
        self.assertEqual(effort, "auto")

        # maya-ik2 (max_top_k=1000): top_k=0 stays off; 1..1000 pass through; >1000 clamps to 1000
        self.assertNotIn("top_k=", server.StrataEngine.sampling_keys({"temperature": 1.0, "top_k": 0}, max_top_k=1000))
        self.assertIn("top_k=200", server.StrataEngine.sampling_keys({"temperature": 1.0, "top_k": 200}, max_top_k=1000).split())
        self.assertIn("top_k=1000", server.StrataEngine.sampling_keys({"temperature": 1.0, "top_k": 5000}, max_top_k=1000).split())
        # Default (other engines, max_top_k=64) preserves upstream behavior
        self.assertIn("top_k=64", server.StrataEngine.sampling_keys({"temperature": 1.0, "top_k": 0}).split())


if __name__ == "__main__":
    unittest.main()
