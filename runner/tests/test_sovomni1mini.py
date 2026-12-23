import tempfile
import unittest
from pathlib import Path

from inferenix.runners import RunnerError
from inferenix.runners.sovomni1mini import MMPROJ_FILENAME, build_command


class SovOmniTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.model = self.root / "SOV-Omni-1-Mini-UD-IQ3_S.gguf"
        self.model.write_bytes(b"GGUF")
        self.mmproj = self.root / MMPROJ_FILENAME
        self.mmproj.write_bytes(b"GGUF")
        self.config = self.root / "inferenix.toml"
        self.config.write_text(
            f'config_version = "4.0.0"\n[sovomni1mini]\nmodel = "{self.model}"\n'
        )

    def command(self, *args):
        return build_command(["--config", str(self.config), *args], "/bin/sh")

    def test_local_audio_default_command(self):
        cmd = self.command()
        for flag, value in (
            ("--model", str(self.model)), ("--mmproj", str(self.mmproj)),
            ("--ctx-size", "8192"), ("--host", "127.0.0.1"),
            ("--temp", "0.0"), ("--gpu-layers", "all"), ("--parallel", "1"),
            ("--flash-attn", "on"),
        ):
            self.assertEqual(cmd[cmd.index(flag) + 1], value)
        self.assertIn("--offline", cmd)
        self.assertIn("--jinja", cmd)
        self.assertIn("--mmproj-offload", cmd)

    def test_cli_overrides_family_and_shared(self):
        alternate = self.root / "alternate.gguf"
        alternate.write_bytes(b"GGUF")
        with self.config.open("a") as fh:
            fh.write('ctx = 4096\n[shared]\nport = 9000\nctx = 2048\nkv = "int8"\n')
        cmd = self.command("--ctx=1024", "--mmproj", str(alternate), "--gpu-layers", "0", "--no-mmproj-offload")
        for flag, value in (
            ("--ctx-size", "1024"), ("--port", "9000"), ("--mmproj", str(alternate)),
            ("--gpu-layers", "0"), ("--cache-type-k", "q8_0"), ("--cache-type-v", "q8_0"),
        ):
            self.assertEqual(cmd[cmd.index(flag) + 1], value)
        self.assertIn("--no-mmproj-offload", cmd)

    def test_missing_projector_refuses_text_only_fallback(self):
        self.mmproj.unlink()
        with self.assertRaisesRegex(RunnerError, "Required audio mmproj"):
            self.command()

    def test_missing_decoder_and_invalid_flags(self):
        with self.assertRaisesRegex(RunnerError, "Invalid port"):
            self.command("--port", "65536")
        with self.assertRaisesRegex(RunnerError, "Decoder and mmproj"):
            self.command("--mmproj", str(self.model))
        self.model.unlink()
        with self.assertRaisesRegex(RunnerError, "readable local decoder"):
            self.command()

    def test_strata_allowlist_is_not_silently_ignored(self):
        with self.config.open("a") as fh:
            fh.write('[shared]\nallowed_hosts = ["trusted.example"]\n')
        with self.assertRaisesRegex(RunnerError, "allowed_hosts"):
            self.command()
