"""Tests for TOML config parsing, semver validation, and section resolution."""

from __future__ import annotations

import os
import tempfile
import unittest
from pathlib import Path

from inferenix import CONFIG_VERSION
from inferenix.config import (
    ConfigError,
    normalize_memory_max,
    parse_config_args,
    resolve_family_config,
)


class ConfigTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp = Path(self._tmp.name)
        self._old_env = os.environ.get("INFERENIX_CONFIG")
        os.environ.pop("INFERENIX_CONFIG", None)

    def tearDown(self) -> None:
        if self._old_env is None:
            os.environ.pop("INFERENIX_CONFIG", None)
        else:
            os.environ["INFERENIX_CONFIG"] = self._old_env
        self._tmp.cleanup()

    def _write(self, name: str, content: str) -> str:
        p = self.tmp / name
        p.write_text(content, encoding="utf-8")
        return str(p)

    def test_parse_config_args_forms(self) -> None:
        p, rest = parse_config_args(["--config", "/a/b.toml", "--port", "9000", "--", "--config", "raw"])
        self.assertEqual(p, "/a/b.toml")
        self.assertEqual(rest, ["--port", "9000", "--", "--config", "raw"])

        p2, rest2 = parse_config_args(["--config=/x.toml", "model.gguf"])
        self.assertEqual(p2, "/x.toml")
        self.assertEqual(rest2, ["model.gguf"])

        for bad in (["--config"], ["--config", ""], ["--config="], ["--config", "--port"]):
            with self.assertRaises(ConfigError):
                parse_config_args(bad)

    def test_missing_explicit_config_fails(self) -> None:
        with self.assertRaises(ConfigError):
            resolve_family_config("qwen4", str(self.tmp / "missing.toml"))

    def test_semver_validation(self) -> None:
        no_ver = self._write("nover.toml", '[shared]\nhost = "127.0.0.1"\n')
        with self.assertRaises(ConfigError):
            resolve_family_config("qwen4", no_ver)

        bad_major = self._write("major.toml", 'config_version = "2.0.0"\n')
        with self.assertRaises(ConfigError) as error:
            resolve_family_config("qwen4", bad_major)
        self.assertIn(CONFIG_VERSION, str(error.exception))
        self.assertIn("docs/config-changelog.md", str(error.exception))
        self.assertIn("update the config", str(error.exception))

        bad_fmt = self._write("fmt.toml", 'config_version = "1.0"\n')
        with self.assertRaises(ConfigError):
            resolve_family_config("qwen4", bad_fmt)

    def test_unknown_section_and_key_rejected(self) -> None:
        bad_sec = self._write("sec.toml", f'config_version = "{CONFIG_VERSION}"\n[bogus]\nfoo = 1\n')
        with self.assertRaises(ConfigError):
            resolve_family_config("qwen4", bad_sec)

        bad_key = self._write("key.toml", f'config_version = "{CONFIG_VERSION}"\n[qwen4]\nbogus = 1\n')
        with self.assertRaises(ConfigError):
            resolve_family_config("qwen4", bad_key)

    def test_type_and_range_validation(self) -> None:
        bad_port = self._write("port.toml", f'config_version = "{CONFIG_VERSION}"\n[shared]\nport = 70000\n')
        with self.assertRaises(ConfigError):
            resolve_family_config("qwen4", bad_port)

        bad_bool = self._write("bool.toml", f'config_version = "{CONFIG_VERSION}"\n[qwen4]\nrdna23 = "yes"\n')
        with self.assertRaises(ConfigError):
            resolve_family_config("qwen4", bad_bool)

        bad_choice = self._write("choice.toml", f'config_version = "{CONFIG_VERSION}"\n[qwen4]\nple_io = "fast"\n')
        with self.assertRaises(ConfigError):
            resolve_family_config("qwen4", bad_choice)

    def test_shared_to_family_and_images_override(self) -> None:
        cfg_path = self._write(
            "ok.toml",
            f'''config_version = "{CONFIG_VERSION}"
[shared]
host = "0.0.0.0"
port = 8081
allowed_hosts = ["a.example.com", " b.example.com "]

[images]
model = "/models/img.gguf"
gpu_policy = "unload"
max_side = 1024
mmap = false

[qwen4]
port = 8082
allowed_hosts = ["q4.example.com"]
ram_cap_gib = 0
ram_headroom_gib = 0.0
memory_max = "none"

[qwen4.images]
gpu_policy = "auto"
max_side = 768
mmap = true

[qwen38.images]
enabled = false
''',
        )
        q4, q4_img, _ = resolve_family_config("qwen4", cfg_path)
        self.assertEqual(q4["host"], "0.0.0.0")
        self.assertEqual(q4["port"], 8082)
        self.assertEqual(q4["allowed_hosts"], ["q4.example.com"])
        self.assertEqual(q4["ram_cap_gib"], 0)
        self.assertEqual(q4["ram_headroom_gib"], 0.0)
        self.assertEqual(normalize_memory_max(q4["memory_max"]), "infinity")
        self.assertTrue(q4_img["enabled"])
        self.assertEqual(q4_img["model"], "/models/img.gguf")
        self.assertEqual(q4_img["gpu_policy"], "auto")
        self.assertEqual(q4_img["max_side"], 768)
        self.assertTrue(q4_img["mmap"])

        q38, q38_img, _ = resolve_family_config("qwen38", cfg_path)
        self.assertEqual(q38["port"], 8081)
        self.assertEqual(q38["allowed_hosts"], ["a.example.com", "b.example.com"])
        self.assertFalse(q38_img["enabled"])
        self.assertEqual(q38_img["max_side"], 1024)

    def test_removed_inkling_section_rejected(self) -> None:
        old = self._write(
            "removed.toml",
            f'config_version = "{CONFIG_VERSION}"\n[inkling2mini]\nmodel = "/models/inkling.gguf"\n',
        )
        with self.assertRaises(ConfigError):
            resolve_family_config("qwen4", old)

    def test_removed_qwen36_section_and_sampling_keys_rejected(self) -> None:
        old = self._write(
            "qwen36.toml",
            f'config_version = "{CONFIG_VERSION}"\n[qwen36]\nmodel = "/models/qwen36.gguf"\n',
        )
        with self.assertRaises(ConfigError):
            resolve_family_config("qwen4", old)

        old_sampling = self._write(
            "qwen36-sampling.toml",
            f'config_version = "{CONFIG_VERSION}"\n[shared]\npresence_penalty = 0.5\n',
        )
        with self.assertRaises(ConfigError):
            resolve_family_config("qwen4", old_sampling)

    def test_memory_max_normalization(self) -> None:
        self.assertEqual(normalize_memory_max(None), "48G")
        self.assertEqual(normalize_memory_max(""), "48G")
        self.assertEqual(normalize_memory_max("60G"), "60G")
        self.assertEqual(normalize_memory_max("none"), "infinity")
        self.assertEqual(normalize_memory_max("OFF"), "infinity")
        self.assertEqual(normalize_memory_max("infinity"), "infinity")


if __name__ == "__main__":
    unittest.main()
