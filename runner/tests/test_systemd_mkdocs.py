"""Tests for systemd cgroup preflight, systemd-run builder, and mkdocs generation."""

from __future__ import annotations

import tempfile
import tomllib
import unittest
from pathlib import Path

from inferenix import CONFIG_VERSION, mkdocs
from inferenix.config import resolve_family_config
from inferenix.systemd import ServiceError, build_systemd_run_cmd, check_memory_controller


class SystemdAndMkdocsTests(unittest.TestCase):
    def test_memory_controller_valid_and_missing_stat(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = Path(td) / "cgroup"
            grp = root / "user.slice/app.slice"
            grp.mkdir(parents=True)
            (root / "cgroup.controllers").write_text("memory\n", encoding="utf-8")
            (root / "user.slice/memory.max").write_text("max\n", encoding="utf-8")
            (root / "user.slice/memory.current").write_text("100\n", encoding="utf-8")
            (grp / "memory.max").write_text("51539607552\n", encoding="utf-8")
            (grp / "memory.current").write_text("200\n", encoding="utf-8")
            (grp / "memory.stat").write_text(
                "inactive_file 10\nfile_dirty 0\nfile_writeback 0\n",
                encoding="utf-8",
            )
            membership = Path(td) / "cgroup_self"
            membership.write_text("0::/user.slice/app.slice\n", encoding="utf-8")

            check_memory_controller(membership, root)

            # Missing memory.stat counter fails
            (grp / "memory.stat").write_text("inactive_file 10\n", encoding="utf-8")
            with self.assertRaises(ServiceError):
                check_memory_controller(membership, root)

    def test_build_systemd_run_cmd_local_and_start(self) -> None:
        cmd = build_systemd_run_cmd(
            unit="strata-qwen4.service",
            mode="local",
            service_mode="start",
            properties=["MemoryMax=48G", "MemorySwapMax=0"],
            cmd=["/bin/server", "arg 1"],
            cwd="/work",
            env_map={"LD_LIBRARY_PATH": "/opt/rocm/lib", "IGNORED": "1"},
        )
        self.assertIn("--setenv=LD_LIBRARY_PATH=/opt/rocm/lib", cmd)
        self.assertNotIn("--setenv=IGNORED=1", cmd)
        self.assertIn("--service-type=exec", cmd)
        self.assertIn("MemoryMax=48G", cmd)
        self.assertEqual(cmd[-3:], ["--", "/bin/server", "arg 1"])

    def test_mkdocs_generated_template_is_valid_toml_and_roundtrips(self) -> None:
        example = mkdocs.render_toml_example()
        parsed = tomllib.loads(example)
        self.assertEqual(parsed["config_version"], CONFIG_VERSION)
        self.assertEqual(parsed["shared"]["host"], "127.0.0.1")
        self.assertEqual(parsed["shared"]["port"], 8080)

        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            (root / "docs").mkdir()
            (root / "docs" / "config-changelog.md").write_text(f"# Changelog\n\n## {CONFIG_VERSION}\n", encoding="utf-8")
            self.assertEqual(mkdocs.main(["--root", str(root), "--write"]), 0)
            self.assertEqual(mkdocs.main(["--root", str(root), "--check"]), 0)

            # Every family resolves cleanly against the generated example template
            tpl_path = str(root / "inferenix.toml.example")
            for fam in ("qwen4", "qwen38", "qwen36", "qwenimage21", "inkling2mini"):
                cfg, _, _ = resolve_family_config(fam, tpl_path)
                self.assertEqual(cfg["host"], "127.0.0.1")


if __name__ == "__main__":
    unittest.main()
