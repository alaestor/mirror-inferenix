#!/usr/bin/env python3
"""Fixed Qwen4/Qwen3.8 local API workloads and raw result capture."""

import argparse
import hashlib
import json
import platform
import subprocess
import time
from pathlib import Path
from urllib.request import Request, urlopen


DECODE_PROMPT = "Write an efficient producer-consumer example in Rust, with a two-paragraph explainer."
QWEN38_DECODE_PROMPT = (
    "Write a complete producer-consumer example in Rust. Include at least 120 lines of well-commented "
    "code covering bounded queues, shutdown, error handling, unit tests, and a runnable main function. "
    "Then give a detailed explanation of the concurrency and failure behavior. Do not abbreviate the code."
)
NEEDLE = "AMBER-7741"
NEEDLE_PARAGRAPH = (
    "Distributed storage systems balance durability, tail latency, and recovery throughput "
    "by striping immutable segments across failure domains while tracking checksummed metadata "
    "in a replicated log. Operators monitor queue depth, compaction backlog, and cache hit "
    "ratios to keep read amplification predictable under bursty workloads. "
)
NEEDLE_PROMPT = (
    "Read the following technical notes carefully and answer the final question.\n\n"
    + "\n".join(
        [NEEDLE_PARAGRAPH] * 39
        + ["Incident archive note: the verified calibration code for rack-14 is AMBER-7741. "]
        + [NEEDLE_PARAGRAPH] * 39
    )
    + "\n\nWhat is the verified calibration code for rack-14? Reply with ONLY the code."
)


def get_json(base: str, path: str) -> dict:
    with urlopen(f"{base}{path}", timeout=10) as response:
        return json.load(response)


def post_json(base: str, path: str, payload: dict) -> dict:
    request = Request(
        f"{base}{path}",
        data=json.dumps(payload, separators=(",", ":")).encode(),
        headers={"Content-Type": "application/json"},
    )
    with urlopen(request, timeout=240) as response:
        return json.load(response)


def memory() -> dict:
    lines = Path("/proc/meminfo").read_text().splitlines()
    values = {line.split(":", 1)[0]: int(line.split()[1]) for line in lines}
    return {"mem_available_mib": round(values["MemAvailable"] / 1024, 1)}


def gpu_memory(kind: str) -> dict:
    if kind == "amd":
        base = Path("/sys/class/drm/card1/device")
        total = int((base / "mem_info_vram_total").read_text())
        used = int((base / "mem_info_vram_used").read_text())
    else:
        output = subprocess.check_output(
            ["nvidia-smi", "--query-gpu=memory.total,memory.used", "--format=csv,noheader,nounits"],
            text=True,
        ).strip().splitlines()[0]
        total_mib, used_mib = (int(part.strip()) for part in output.split(","))
        total, used = total_mib * 1048576, used_mib * 1048576
    return {
        "vram_total_mib": round(total / 1048576, 1),
        "vram_used_mib": round(used / 1048576, 1),
        "vram_free_mib": round((total - used) / 1048576, 1),
    }


def decode_request(model: str, tokens: int, protocol: str = "qwen4-v1") -> dict:
    if protocol not in ("qwen4-v1", "qwen38-v1"):
        raise ValueError(f"unsupported benchmark protocol: {protocol}")
    return {
        "model": model,
        "messages": [{"role": "user", "content": QWEN38_DECODE_PROMPT if protocol == "qwen38-v1" else DECODE_PROMPT}],
        "temperature": 0,
        "max_tokens": tokens,
        "chat_template_kwargs": {"reasoning_effort": "low"},
        "stream": False,
    }


def needle_request(model: str) -> dict:
    return {
        "model": model,
        "messages": [{"role": "user", "content": NEEDLE_PROMPT}],
        "temperature": 0,
        "max_tokens": 32,
        "chat_template_kwargs": {"reasoning_effort": "off"},
        "stream": False,
    }


def capture(base: str, payload: dict, output: Path, gpu: str) -> dict:
    started = time.monotonic()
    response = post_json(base, "/v1/chat/completions", payload)
    wall_s = round(time.monotonic() - started, 3)
    metrics = get_json(base, "/metrics")
    telemetry = {**memory(), **gpu_memory(gpu)}
    record = {
        "request": payload,
        "response": response,
        "metrics": metrics,
        "telemetry": telemetry,
        "wall_s": wall_s,
    }
    output.write_text(json.dumps(record, indent=2) + "\n")
    timings = response.get("timings", {})
    engine = metrics.get("engine", {})
    latest = (metrics.get("requests") or [{}])[0]
    result = {
        "file": output.name,
        "tokens": timings.get("predicted_n"),
        "decode_tok_s": timings.get("predicted_per_second"),
        "prefill_tok_s": timings.get("prompt_per_second"),
        "draft_offered": timings.get("draft_n"),
        "draft_accepted": timings.get("draft_n_accepted"),
        "expert_hit": latest.get("hit_rate"),
        "expert_slots": engine.get("expert_slots"),
        "prompt_cached": timings.get("cache_n"),
        **telemetry,
    }
    if "needle" in output.name:
        choice = (response.get("choices") or [{}])[0]
        message = choice.get("message") or {}
        result["needle_ok"] = (message.get("content") or "").strip() == NEEDLE
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base-url", default="http://127.0.0.1:18080")
    parser.add_argument("--model", required=True)
    parser.add_argument("--protocol", choices=("qwen4-v1", "qwen38-v1"), default="qwen4-v1")
    parser.add_argument("--gpu", choices=("amd", "nvidia"), required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--engine-config", type=Path, required=True)
    args = parser.parse_args()
    args.output_dir.mkdir(parents=True, exist_ok=False)
    config = json.loads(args.engine_config.read_text())
    get_json(args.base_url, "/health")
    report = {
        "protocol": args.protocol,
        "host": platform.node(),
        "model": args.model,
        "engine_config": config,
        "engine_config_sha256": hashlib.sha256(args.engine_config.read_bytes()).hexdigest(),
        "runs": [],
    }
    for name, payload in (
        ("warmup", decode_request(args.model, 128, args.protocol)),
        ("decode1", decode_request(args.model, 1024, args.protocol)),
        ("decode2", decode_request(args.model, 1024, args.protocol)),
        ("needle", needle_request(args.model)),
    ):
        result = capture(args.base_url, payload, args.output_dir / f"{name}.json", args.gpu)
        report["runs"].append({"name": name, **result})
        print(json.dumps(report["runs"][-1]), flush=True)
    (args.output_dir / "summary.json").write_text(json.dumps(report, indent=2) + "\n")


if __name__ == "__main__":
    main()
