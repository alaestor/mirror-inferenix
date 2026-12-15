"""Tests for all model family runners (qwen4, qwen38, qwen36, qwenimage21, inkling2mini)."""

from __future__ import annotations

import os
import stat
import tempfile
import unittest
from pathlib import Path

from inferenix import CONFIG_VERSION
from inferenix.runners import RunnerError, inkling2mini, qwen4, qwen36, qwen38, qwenimage21


def _touch(path: Path, data: str = "ok", executable: bool = False) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(data, encoding="utf-8")
    if executable:
        path.chmod(path.stat().st_mode | stat.S_IXUSR)
    return path


class RunnerTests(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.tmp = Path(self._tmp.name)
        self._old_cfg = os.environ.get("INFERENIX_CONFIG")
        os.environ.pop("INFERENIX_CONFIG", None)

    def tearDown(self) -> None:
        if self._old_cfg is None:
            os.environ.pop("INFERENIX_CONFIG", None)
        else:
            os.environ["INFERENIX_CONFIG"] = self._old_cfg
        self._tmp.cleanup()

    def test_qwen4_serve_dflash2_ram_headroom_and_images(self) -> None:
        m1 = _touch(self.tmp / "models/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf", "s1")
        m2 = _touch(self.tmp / "models/Qwen4-35B-A3B-UD-IQ4_XS-00002-of-00002.gguf", "s2")
        mmproj = _touch(self.tmp / "models/mmproj-BF16.gguf", "mm")
        prep = self.tmp / "prepared"
        _touch(prep / "trunk40.gguf", "trunk")
        for f in ("dense.bin", "index.txt", "native_experts.txt", "expert-profile.bin", "tokenizer/vocab.json"):
            _touch(prep / "pack" / f)
        df2 = _touch(prep / "dflash2/dflash2.pack", "df2")
        vocab = _touch(prep / "dflash2/draft_vocab.bin", "voc")
        img_m = _touch(self.tmp / "img/qwen-image-2.1-turbo-Q6_K.gguf", "im")
        _touch(self.tmp / "img/qwen_image_2.1_vae_bf16.safetensors", "vae")
        _touch(self.tmp / "img/Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf", "llm")

        cfg_file = _touch(
            self.tmp / "qwen4.toml",
            f'''config_version = "{CONFIG_VERSION}"
[qwen4]
host = "0.0.0.0"
port = 8081
model = "{m1}"
prepared_dir = "{prep}"
mmproj = "{mmproj}"
use_dflash2 = true
draft_conf = 0.5
ram_cap_gib = 0
ram_headroom_gib = 0.0
memory_max = "none"
allowed_hosts = ["apc.tailnet.0x04.cc"]

[qwen4.images]
model = "{img_m}"
gpu_policy = "auto"
''',
        )
        rt = qwen4.Qwen4Runtime(
            engine="/fake/strata",
            backend="hip",
            vision="/fake/strata-vision",
            python="/fake/python",
            sd_cli="/fake/sd-cli",
            sd_backend="hip",
        )
        strata_cfg, cmd, props = qwen4.build_serve_plan(["--config", str(cfg_file)], rt)
        self.assertEqual(strata_cfg["drafting"], "manual")
        self.assertEqual(strata_cfg["backend"], "hip")
        self.assertEqual(strata_cfg["allowed_hosts"], ["apc.tailnet.0x04.cc"])
        self.assertIn("--draft", strata_cfg["args"])
        self.assertIn("dflash2", strata_cfg["args"])
        self.assertIn(str(df2), strata_cfg["args"])
        self.assertIn(str(vocab), strata_cfg["args"])
        self.assertIn(str(m2), strata_cfg["args"])
        self.assertNotIn("--resident-budget-gib", strata_cfg["args"])
        self.assertEqual(strata_cfg["env"]["STRATA_RDNA23"], "1")
        self.assertEqual(strata_cfg["env"]["STRATA_RESIDENT_HEADROOM_GIB"], "0")
        self.assertEqual(strata_cfg["images"]["quant"], "Q6_K")
        self.assertEqual(props, ["MemoryMax=infinity", "MemorySwapMax=0"])
        self.assertIn("--offline", cmd)

    def test_qwen38_serve_ram_cap_disable_and_headroom(self) -> None:
        model = _touch(self.tmp / "q38/model.gguf", "m")
        prep = self.tmp / "q38_prep"
        for f in ("dense.bin", "index.txt", "native_experts.txt", "expert-profile.bin"):
            _touch(prep / "pack" / f)
        cfg_file = _touch(
            self.tmp / "qwen38.toml",
            f'''config_version = "{CONFIG_VERSION}"
[qwen38]
model = "{model}"
prepared_dir = "{prep}"
use_mtp = false
ram_cap_gib = 0
ram_headroom_gib = 1.5
memory_max = "60G"
''',
        )
        rt = qwen38.Qwen38Runtime(
            engine="/fake/strata",
            backend="hip",
            vision="/fake/strata-vision",
            python="/fake/python",
        )
        strata_cfg, _cmd, props = qwen38.build_serve_plan(["--config", str(cfg_file)], rt)
        self.assertNotIn("--resident-budget-gib", strata_cfg["args"])
        self.assertEqual(strata_cfg["env"]["STRATA_RESIDENT_HEADROOM_GIB"], "1.5")
        self.assertEqual(props, ["MemoryMax=60G", "MemorySwapMax=0"])

    def test_qwen36_command_and_engine_rejection(self) -> None:
        cfg_file = _touch(
            self.tmp / "q36.toml",
            f'''config_version = "{CONFIG_VERSION}"
[qwen36]
model = "/models/qwen36.gguf"
model_name = "qwen36-custom"
ctx = 16384
temperature = 0.7
''',
        )
        rt = qwen36.Qwen36Runtime(unbiased_strata="/fake/unbiased-strata")
        cmd = qwen36.build_command(["--config", str(cfg_file), "--", "--lookup", "0"], rt)
        self.assertIn("--alias", cmd)
        self.assertIn("qwen36-custom", cmd)
        self.assertIn("--temp", cmd)
        self.assertIn("--max-context", cmd)
        self.assertIn("16384", cmd)
        self.assertEqual(cmd[-2:], ["--lookup", "0"])

        with self.assertRaises(RunnerError):
            qwen36.build_command(["--config", str(cfg_file), "--engine", "other"], rt)

    def test_qwenimage21_standalone_and_ui(self) -> None:
        sd_srv = _touch(self.tmp / "bin/sd-server", "#!/bin/sh\n", executable=True)
        ui = _touch(self.tmp / "index.html", "<html></html>")
        img_m = _touch(self.tmp / "img/qwen-image-2.1-turbo-Q4_K_M.gguf", "im")
        _touch(self.tmp / "img/qwen_image_2.1_vae_bf16.safetensors", "vae")
        _touch(self.tmp / "img/Qwen3-VL-8B-Instruct-UD-Q4_K_XL.gguf", "llm")
        cfg_file = _touch(
            self.tmp / "q21.toml",
            f'''config_version = "{CONFIG_VERSION}"
[images]
model = "{img_m}"

[qwenimage21]
port = 8090
vae_tiling = true
ui = true
''',
        )
        rt = qwenimage21.QwenImage21Runtime(sd_server=str(sd_srv), ui_html=str(ui))
        cmd = qwenimage21.build_command(["--config", str(cfg_file)], rt)
        self.assertIn("--listen-port", cmd)
        self.assertIn("8090", cmd)
        self.assertIn("--vae-tiling", cmd)
        self.assertIn("--serve-html-path", cmd)
        self.assertIn(str(ui), cmd)
        self.assertIn("--sigmas", cmd)

    def test_inkling2mini_strata_and_maya(self) -> None:
        model = _touch(self.tmp / "inkling.gguf", "gguf")
        front = _touch(self.tmp / "bin/unbiased-strata", "#!/bin/sh\n", executable=True)
        eng = _touch(self.tmp / "bin/strata-inkling", "#!/bin/sh\n", executable=True)
        cfg_file = _touch(
            self.tmp / "ink.toml",
            f'''config_version = "{CONFIG_VERSION}"
[inkling2mini]
model = "{model}"
kv = "fp8"
ctx = 8192
''',
        )
        rt_s = inkling2mini.StrataInklingRuntime(frontend=str(front), engine=str(eng))
        cmd = inkling2mini.build_strata_command(["--config", str(cfg_file)], rt_s)
        self.assertIn("--kv", cmd)
        self.assertIn("fp8", cmd)
        self.assertIn("8192", cmd)

        # Maya rejects GGUF draft
        bad_draft = _touch(self.tmp / "draft.gguf", "bad")
        maya_cfg = _touch(
            self.tmp / "maya.toml",
            f'''config_version = "{CONFIG_VERSION}"
[inkling2mini]
model = "{model}"
draft = "{bad_draft}"
''',
        )
        srv_py = _touch(self.tmp / "server.py", "")
        tok_py = _touch(self.tmp / "tok.py", "")
        tpl = _touch(self.tmp / "tpl.jinja", "")
        rt_m = inkling2mini.MayaRuntime(
            engine=str(eng),
            vision="",
            python="/fake/python",
            server_py=str(srv_py),
            tokenizer_tool=str(tok_py),
            chat_template=str(tpl),
        )
        with self.assertRaises(RunnerError):
            inkling2mini.build_maya_plan(["--config", str(maya_cfg)], rt_m)


if __name__ == "__main__":
    unittest.main()
