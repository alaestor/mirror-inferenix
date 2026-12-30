import json
import sys
import tempfile
import unittest
from pathlib import Path
from types import ModuleType
from unittest.mock import patch

from inferenix.runners import RunnerError
from inferenix.runners.muse15glimmer import build_profile, serve


class Muse15GlimmerTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.model = self.root / "Muse-Glimmer-1.5-30B-Uncensored-IQ4_XS.gguf"
        self.model.write_bytes(b"GGUF")
        self.draft = self.root / "dflash-Muse-Glimmer-1.5-30B-Q8_0.gguf"
        self.draft.write_bytes(b"GGUF")
        self.mmproj = self.root / "mmproj-Muse-Glimmer-1.5-30B-Uncensored-BF16.gguf"
        self.mmproj.write_bytes(b"GGUF")
        self.config = self.root / "inferenix.toml"
        self.config.write_text(
            f'config_version = "4.0.0"\n[muse15glimmer]\nmodel = "{self.model}"\n'
        )

    def command(self, *args):
        return build_profile(["--config", str(self.config), *args], "/bin/sh", self.root)["args"]

    def test_default_command(self):
        cmd = self.command()
        for flag, value in (
            ("--model", str(self.model)),
            ("--ctx", "131072"),
            ("--kv", "q8_0"),
            ("--kv-swa", "auto"),
            ("--parallel", "1"),
            ("--prefill-chunk", "1024"),
            ("--host-selector", "auto"),
            ("--suffix", "0"),
            ("--prefill-fp8", "auto"),
            ("--vision-mode", "auto"),
            ("--mmproj-ram", "0"),
        ):
            self.assertEqual(cmd[cmd.index(flag) + 1], value)
        self.assertNotIn("--draft", cmd)
        self.assertNotIn("--mmproj", cmd)
        self.assertEqual(cmd[-1], "--serve")

    def test_draft_mmproj_and_cli_overrides(self):
        with self.config.open("a") as fh:
            fh.write(
                f'draft = "{self.draft}"\n'
                f'mmproj = "{self.mmproj}"\n'
                '[shared]\nkv = "int8"\nctx = 32768\n'
            )
        cmd = self.command("--draft-k", "8", "--kv", "q4_0", "--kv-swa", "int8", "--mmproj-ram")
        for flag, value in (
            ("--draft", str(self.draft)),
            ("--draft-k", "8"),
            ("--mmproj", str(self.mmproj)),
            ("--kv", "q4_0"),
            ("--kv-swa", "q8_0"),
            ("--mmproj-ram", "1"),
        ):
            self.assertEqual(cmd[cmd.index(flag) + 1], value)

    def test_draft_seven_from_config_and_cli(self):
        with self.config.open("a") as fh:
            fh.write(f'draft = "{self.draft}"\n')
        cmd = self.command("--draft-k", "7")
        self.assertEqual(cmd[cmd.index("--draft-k") + 1], "7")
        with self.config.open("a") as fh:
            fh.write("draft_k = 7\n")
        cmd = self.command()
        self.assertEqual(cmd[cmd.index("--draft-k") + 1], "7")

    def test_validation_errors(self):
        with self.assertRaisesRegex(RunnerError, "Invalid ctx"):
            self.command("--ctx", "0")
        with self.assertRaisesRegex(RunnerError, "draft_k"):
            self.command("--draft-k", "12")
        with self.assertRaisesRegex(RunnerError, "Draft GGUF"):
            self.command("--draft", str(self.root / "missing.gguf"))
        with self.assertRaisesRegex(RunnerError, "mmproj GGUF"):
            self.command("--mmproj", str(self.root / "missing.gguf"))
        self.model.unlink()
        with self.assertRaisesRegex(RunnerError, "readable local GGUF"):
            self.command()

    def test_http_profile_and_serve(self):
        with self.config.open("a") as fh:
            fh.write('[shared]\nallowed_hosts = ["trusted.example"]\nhost = "127.0.0.1"\nport = 9001\n')
        server = ModuleType("serve.server")

        def main(argv):
            self.assertIn("--offline", argv)
            self.assertEqual(argv[argv.index("--port") + 1], "9002")
            path = Path(argv[argv.index("--config") + 1])
            profile = json.loads(path.read_text())
            self.assertEqual(profile["model_name"], "custom-muse")
            self.assertEqual(profile["host"], "127.0.0.1")
            self.assertEqual(profile["allowed_hosts"], ["trusted.example"])
            self.assertEqual(profile["arch"], "muse-glimmer")
            self.assertEqual(profile["args"][-1], "--serve")
            self.assertEqual(profile["exe"], "/bin/sh")
            self.assertEqual(Path(profile["tokenizer"]).parent, path.parent)
            self.profile_path = path
            return 0
        server.main = main
        with patch.dict(sys.modules, {"serve.server": server}):
            self.assertEqual(serve(["--config", str(self.config), "--port", "9002",
                                    "--model-name", "custom-muse"], "/bin/sh"), 0)
        self.assertFalse(self.profile_path.exists())

    def test_invalid_port(self):
        with self.assertRaisesRegex(RunnerError, "Invalid port"):
            self.command("--port", "0")

    def test_http_defaults_and_override(self):
        argv = ["--config", str(self.config)]
        defaults = build_profile(argv, "/bin/sh", self.root)
        self.assertEqual(defaults["host"], "127.0.0.1")
        self.assertEqual(defaults["port"], 8080)
        self.assertEqual(defaults["model_name"], "muse-glimmer-1.5-30b")
        profile = build_profile(argv + ["--host", "localhost", "--allowed-hosts", "a.example, b.example"],
                                "/bin/sh", self.root)
        self.assertEqual(profile["host"], "localhost")
        self.assertEqual(profile["allowed_hosts"], ["a.example", "b.example"])
