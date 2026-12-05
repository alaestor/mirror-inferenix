"""Regression checks for inferenix's patched Maya Inkling-2-Mini frontend."""
from __future__ import annotations

import contextlib
import io
import tempfile
import unittest
from pathlib import Path

from PIL import Image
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

    def test_inkling_decimal_reasoning_effort_and_ceiling(self):
        # Config validation accepts 0.0..0.99 decimals for Inkling and rejects out-of-range values
        self.assertEqual(frontend.config_effort(0.3, False, inkling=True), 0.3)
        self.assertEqual(frontend.config_effort("0.25", False, inkling=True), 0.25)
        self.assertEqual(frontend.config_effort(0.0, False, inkling=True), 0.0)
        self.assertEqual(frontend.config_effort("low", False, inkling=True), "low")
        for bad in (-0.1, 1.0, 1.5, "nan", "inf"):
            with self.assertRaises(ValueError):
                frontend.config_effort(bad, False, inkling=True)

        # Ceiling validation accepts decimals and concrete names, rejects auto / out-of-range
        self.assertEqual(frontend.inkling_effort_max(0.3), 0.3)
        self.assertEqual(frontend.inkling_effort_max("low"), 0.2)
        self.assertEqual(frontend.inkling_effort_max("xhigh"), 0.99)
        for bad in ("auto", -0.1, 1.0, "bogus"):
            with self.assertRaises(ValueError):
                frontend.inkling_effort_max(bad)

        # Service.prepare + Service.chat_prompt apply default_effort and effort_max ceiling
        tok = server.ByteTokenizer()
        svc = server.Service(server.MockEngine(tok, ["ok"]), tok, self.tpl, model_name="inkling-2-mini")
        svc.default_effort = 0.25
        svc.effort_max = 0.3

        def rendered_for(req, api="openai"):
            if api == "openai":
                msgs, tools, kw = frontend.openai_to_messages(req, inkling=True)
            else:
                msgs, tools, kw = frontend.anthropic_to_messages(req, inkling=True)
            ids, _, _ = svc.prepare(msgs, tools, kw, 64)
            return tok.decode(ids)

        ask_oai = {"messages": [{"role": "user", "content": "hi"}]}
        # Unspecified -> default_effort (0.25)
        self.assertIn("Thinking effort level: 0.25<|end_message|>", rendered_for(ask_oai))
        # Client "xhigh" (0.99) -> clamped to ceiling 0.3
        self.assertIn(
            "Thinking effort level: 0.3<|end_message|>",
            rendered_for({**ask_oai, "reasoning_effort": "xhigh"}),
        )
        # Client "low" (0.2) -> stays below ceiling at 0.2
        self.assertIn(
            "Thinking effort level: 0.2<|end_message|>",
            rendered_for({**ask_oai, "reasoning_effort": "low"}),
        )
        # Client explicit decimal 0.15 -> stays at 0.15
        self.assertIn(
            "Thinking effort level: 0.15<|end_message|>",
            rendered_for({**ask_oai, "reasoning_effort": 0.15}),
        )
        # Client "none" -> stays off (0)
        self.assertIn(
            "Thinking effort level: 0<|end_message|>",
            rendered_for({**ask_oai, "reasoning_effort": "none"}),
        )
        # Anthropic high budget_tokens (maps to max=0.99) -> clamped to ceiling 0.3
        self.assertIn(
            "Thinking effort level: 0.3<|end_message|>",
            rendered_for(
                {
                    "messages": [{"role": "user", "content": "hi"}],
                    "thinking": {"type": "enabled", "budget_tokens": 16000},
                },
                api="anthropic",
            ),
        )
        # Anthropic disabled thinking -> stays off (0)
        self.assertIn(
            "Thinking effort level: 0<|end_message|>",
            rendered_for(
                {
                    "messages": [{"role": "user", "content": "hi"}],
                    "thinking": {"type": "disabled"},
                },
                api="anthropic",
            ),
        )
        # Ceiling alone (no default_effort) clamps template default 0.9 -> 0.3
        svc.default_effort = None
        self.assertIn("Thinking effort level: 0.3<|end_message|>", rendered_for(ask_oai))

    def test_inkling_vision_expands_image_tokens_and_pillow_normalizes(self):
        class InkVisionTok(server.ByteTokenizer):
            SPECIALS = server.ByteTokenizer.SPECIALS + [
                "<|message_user|>",
                "<|message_model|>",
                "<|message_system|>",
                "<|content_text|>",
                "<|content_image|>",
                "<|unused_200054|>",
                "<|end_message|>",
                "<|content_model_end_sampling|>",
            ]
            special_tokens = {s: 256 + k for k, s in enumerate(SPECIALS)}
            special_ids = {"eos": special_tokens["<|content_model_end_sampling|>"]}

        class FakeVision:
            owed = False

            def __init__(self, d: Path):
                self.dir = d
                self.rows = d / "img.sve"
                self.rows.write_bytes(b"SVE1rows")

            def encode(self, source):
                return self.rows, 4

            def active(self):
                return contextlib.nullcontext(self)

        tok = InkVisionTok()
        with tempfile.TemporaryDirectory() as td:
            svc = server.Service(
                server.MockEngine(tok, ["ok"]),
                tok,
                self.tpl,
                model_name="inkling-2-mini",
                vision=FakeVision(Path(td)),
            )
            req = {
                "messages": [
                    {
                        "role": "user",
                        "content": [
                            {"type": "text", "text": "Describe this."},
                            {"type": "image_url", "image_url": {"url": "data:image/png;base64,AAAA"}},
                        ],
                    }
                ]
            }
            msgs, tools, kw = frontend.openai_to_messages(req, inkling=True)
            ids, _, _ = svc.prepare(msgs, tools, kw, 64)
            pad = tok.special_tokens["<|unused_200054|>"]
            self.assertEqual(ids.count(pad), 4)
            self.assertIsNotNone(svc.embeddings)
            self.assertEqual(svc.embeddings.path.read_bytes(), b"SVE1rows")
            svc.embeddings.path.unlink(missing_ok=True)

        # Pillow is bundled so non-stb_image formats (e.g. WebP) convert to PNG.
        buf = io.BytesIO()
        Image.new("RGBA", (4, 4), (10, 20, 30, 128)).save(buf, format="WEBP")
        png = server.Vision.normalize(buf.getvalue())
        self.assertTrue(png.startswith(b"\x89PNG\r\n\x1a\n"))


if __name__ == "__main__":
    unittest.main()
