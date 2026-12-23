import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from inferenix.runners import RunnerError
from inferenix.runners.nemochonknano import build_command, serve


class NemoChonkTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.model = Path(tmp.name) / "model.gguf"
        self.model.write_bytes(b"GGUF")
        self.config = Path(tmp.name) / "inferenix.toml"
        self.config.write_text(
            f'config_version = "4.0.0"\n[nemochonknano]\nmodel = "{self.model}"\n'
        )
        self.args = ["--config", str(self.config)]

    def test_default_command(self):
        cmd, memory = build_command(self.args, "/bin/sh")
        self.assertEqual(memory, "48G")
        self.assertEqual(dict(zip(cmd[1::2], cmd[2::2])), {
            "--model": str(self.model), "--host": "127.0.0.1", "--port": "8080",
            "--served-model-name": "nemochonknano-q4", "--ctx": "131072",
            "--kv": "q8_0", "--vram-experts-gb": "6.0", "--vram-reserve-gb": "8.5",
            "--expert-profile": "off", "--mtp": "0", "--temp": "1.0",
            "--top-p": "1.0", "--min-p": "0.005",
        })

    def test_overrides_and_memory_policy(self):
        with self.config.open("a") as fh:
            fh.write('[shared]\nctx = 8192\nport = 9000\n')
        with patch("inferenix.runners.nemochonknano.run_in_systemd", return_value=0) as run:
            self.assertEqual(serve([*self.args, "--ctx", "32768", "--kv", "int8",
                                    "--vram-experts-gib", "-1"], "/bin/sh"), 0)
        kwargs = run.call_args.kwargs
        self.assertEqual(kwargs["properties"], ["MemoryMax=48G", "MemorySwapMax=0"])
        cmd = kwargs["cmd"]
        for flag, value in (("--ctx", "32768"), ("--port", "9000"),
                            ("--kv", "q8_0"), ("--vram-experts-gb", "-1.0")):
            self.assertEqual(cmd[cmd.index(flag) + 1], value)

    def test_optional_projector_and_mtp_with_cli_override(self):
        mmproj = self.model.parent / "mmproj.gguf"
        mtp = self.model.parent / "mtp.gguf"
        override = self.model.parent / "override.gguf"
        for path in (mmproj, mtp, override):
            path.write_bytes(b"GGUF")
        with self.config.open("a") as fh:
            fh.write(f'mmproj = "{mmproj}"\nmtp = "{mtp}"\nmtp_depth = 2\n')
        cmd, _ = build_command([*self.args, "--mtp", str(override), "--mtp-depth", "5"], "/bin/sh")
        for flag, value in (("--mtp", "1"), ("--mtp-gguf", str(override)),
                            ("--mtp-depth", "5"), ("--mmproj", str(mmproj))):
            self.assertEqual(cmd[cmd.index(flag) + 1], value)

    def test_invalid_optional_files_and_depth(self):
        empty = self.model.parent / "empty.gguf"
        empty.touch()
        for args in (["--mtp", "/missing.gguf"], ["--mmproj", str(empty)],
                     ["--mtp-depth", "0"], ["--mtp-depth", "6"]):
            with self.subTest(args=args), self.assertRaises(RunnerError):
                build_command([*self.args, *args], "/bin/sh")

    def test_rejects_invalid_settings(self):
        for args in (["--port", "0"], ["--kv", "fp16"], ["--vram-experts-gib", "-0.5"],
                     ["--vram-reserve-gib", "nan"], ["--model", "/missing.gguf"]):
            with self.subTest(args=args), self.assertRaises(RunnerError):
                build_command([*self.args, *args], "/bin/sh")
        with self.config.open("a") as fh:
            fh.write('allowed_hosts = ["trusted.example"]\n')
        with self.assertRaisesRegex(RunnerError, "allowlists"):
            build_command(self.args, "/bin/sh")
