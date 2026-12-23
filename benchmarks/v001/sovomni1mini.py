#!/usr/bin/env python3
"""SOV-Omni-1-Mini v1 single-host greedy text and private audio pilot."""

import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import socket
import subprocess
import threading
import time
from urllib.request import Request, build_opener, ProxyHandler
import wave

PROTOCOL = "sovomni1mini-v1"
TEXT_PROMPT = (
    "Write a complete producer-consumer example in Rust using a bounded queue. "
    "Include a runnable main function, clean shutdown, error handling, tests, "
    "and explain how backpressure works."
)
AUDIO_INSTRUCTIONS = (
    "Transcribe the speech in this clip as accurately and verbatim as possible. "
    "Identify what the clip is from if you can, and explicitly say if you are unsure. "
    "Describe the tone of voice. Use separate sections for transcript, source, and tone."
)
GPU = Path("/sys/class/drm/card1/device")
HTTP = build_opener(ProxyHandler({}))


def save_json(path, value):
    path.write_text(json.dumps(value, indent=2) + "\n")


def get_json(base, path):
    with HTTP.open(base + path, timeout=5) as response:
        return json.load(response)


def audio_message(path):
    with wave.open(str(path), "rb") as audio:
        if audio.getframerate() != 16000 or audio.getnchannels() != 1:
            raise ValueError("Audio must be a local 16 kHz mono WAV.")
    return [
        {"role": "system", "content": AUDIO_INSTRUCTIONS},
        {"role": "user", "content": [
            {"type": "input_audio", "input_audio": {
                "format": "wav", "data": base64.b64encode(path.read_bytes()).decode("ascii")
            }}
        ]},
    ]


def measure(base, out, name, payload):
    save_json(out / f"{name}.request.json", payload)
    request = Request(
        base + "/v1/chat/completions",
        data=json.dumps(payload).encode(),
        headers={"Content-Type": "application/json"},
    )
    start = time.monotonic()
    first = None
    usage = timings = finish = None
    content = []
    with HTTP.open(request, timeout=240) as response, (out / f"{name}.sse").open("wb") as raw:
        for line in response:
            raw.write(line)
            if not line.startswith(b"data: "):
                continue
            value = line[6:].strip()
            if value == b"[DONE]":
                break
            chunk = json.loads(value)
            if chunk.get("error"):
                raise RuntimeError(f"{name}: inference stream returned an error; see saved SSE.")
            usage = chunk.get("usage") or usage
            timings = chunk.get("timings") or timings
            for choice in chunk.get("choices", []):
                finish = choice.get("finish_reason") or finish
                delta = choice.get("delta", {})
                if delta.get("content"):
                    if first is None:
                        first = time.monotonic() - start
                    content.append(delta["content"])

    (out / f"{name}.txt").write_text("".join(content) + "\n")
    result = {
        "workload": name, "ttft_s": first, "elapsed_s": time.monotonic() - start,
        "usage": usage, "timings": timings, "finish_reason": finish,
    }
    save_json(out / f"{name}.summary.json", result)
    if not timings or not finish or first is None:
        raise RuntimeError(f"{name}: incomplete response; see saved artifacts.")
    print(json.dumps(result), flush=True)
    return result


def telemetry(pid, stop, samples, start):
    while not stop.is_set():
        try:
            status = Path(f"/proc/{pid}/status").read_text().splitlines()
            rss = next((int(line.split()[1]) for line in status if line.startswith("VmRSS:")), 0)
        except FileNotFoundError:
            rss = 0
        samples.append({
            "elapsed_s": time.monotonic() - start,
            "vram_used_mib": int((GPU / "mem_info_vram_used").read_text()) / 1048576,
            "server_rss_mib": rss / 1024,
        })
        stop.wait(0.2)


def run_start(args, out, audio):
    out.mkdir()
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    base = f"http://127.0.0.1:{port}"
    cmd = [str(args.runner), "--config", str(args.config), "--host", "127.0.0.1", "--port", str(port)]
    save_json(out / "command.json", cmd)
    start = time.monotonic()
    samples = []
    stop = threading.Event()
    with (out / "server.log").open("wb") as log:
        process = subprocess.Popen(cmd, stdout=log, stderr=subprocess.STDOUT)
        monitor = threading.Thread(target=telemetry, args=(process.pid, stop, samples, start))
        monitor.start()
        try:
            while True:
                if process.poll() is not None or time.monotonic() - start > 180:
                    raise RuntimeError("Server failed to become ready; see server.log.")
                try:
                    if get_json(base, "/health").get("status") == "ok":
                        break
                except OSError:
                    pass
                time.sleep(0.5)
            ready = time.monotonic() - start
            props = get_json(base, "/props")
            save_json(out / "props.json", props)
            default = props["default_generation_settings"]
            assert default["params"]["temperature"] == 0, "Model card requires greedy defaults"
            assert default["n_ctx"] == 8192 and props["modalities"]["audio"], "Expected card context and audio"
            common = {
                "model": props["model_alias"], "stream": True, "stream_options": {"include_usage": True},
                "cache_prompt": False, "chat_template_kwargs": {"enable_thinking": False},
            }
            # Omit sampling fields for the warm-up; the server's defaults are independently checked above.
            warm = measure(base, out, "warmup", dict(common, messages=[
                {"role": "user", "content": "Explain what a bounded queue is in a few sentences."}
            ], max_tokens=64))
            scored = dict(common, temperature=0, seed=42, **{
                name: default["params"][name] for name in ("top_k", "top_p", "min_p")
            })
            text = measure(base, out, "text", dict(scored, messages=[
                {"role": "user", "content": TEXT_PROMPT}
            ], max_tokens=512))
            voice = measure(base, out, "audio", dict(scored, messages=audio, max_tokens=1024))
            result = {"startup_s": ready, "requests": [warm, text, voice]}
        finally:
            process.terminate()
            try:
                process.wait(timeout=15)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
            stop.set()
            monitor.join()
            save_json(out / "telemetry.json", samples)
    result.update({
        "peak_vram_mib": max(s["vram_used_mib"] for s in samples),
        "peak_server_rss_mib": max(s["server_rss_mib"] for s in samples),
    })
    save_json(out / "summary.json", result)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runner", type=Path, required=True)
    parser.add_argument("--config", type=Path, required=True)
    parser.add_argument("--audio", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    args = parser.parse_args()
    os.umask(0o077)
    args.output_dir.mkdir(parents=True)
    audio = audio_message(args.audio)
    save_json(args.output_dir / "protocol.json", {
        "protocol": PROTOCOL, "host": socket.gethostname(), "kernel": os.uname().release,
        "audio_sha256": hashlib.sha256(args.audio.read_bytes()).hexdigest(),
        "runner": str(args.runner), "config": str(args.config),
    })
    runs = []
    for i in range(1, 3):
        runs.append(run_start(args, args.output_dir / f"start-{i}", audio))
        save_json(args.output_dir / "summary.json", runs)


if __name__ == "__main__":
    main()
