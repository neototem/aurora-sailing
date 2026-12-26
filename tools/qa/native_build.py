#!/usr/bin/env python3
"""Build and smoke-test Aurora's native Windows release. Python 3.9+, stdlib only."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

PINNED = "4.7.2"
PRESET = "Windows Desktop"
ASSETS = {
    "art/ocean0.bin": 160 * 160 * 170 * 4 * 2,
    "art/ocean1.bin": 160 * 160 * 102 * 4 * 2,
    "art/ocean2.bin": 128 * 128 * 76 * 4 * 2,
    "art/froth.bin": 768 * 768 * 4,
    "art/air_response.bin": 768 * 768 * 4,
}
AUDIO = "swell wake gust rain chop shrouds blocks spray breaking canvas snap planks timber groan thunder".split()
ERR = re.compile(r"(?im)^\s*(?:(?:SCRIPT|SHADER|USER) ERROR:|ERROR:|Parse Error:|WARNING:\s*Sound file missing:)")
REF = re.compile(r"""["']res://([^"'\r\n]+)["']""")
ROOT = Path(__file__).resolve().parents[2]


def fail(why):
    raise RuntimeError(why)


def asset(root, path):
    f = root / path
    if not f.is_file() or f.stat().st_size == 0:
        fail(f"Missing or empty: {path}. Use the full source checkout, not just scripts.")
    if f.stat().st_size < 1024 and f.read_bytes().startswith(b"version https://git-lfs.github.com/spec/v1"):
        fail(f"Git LFS pointer instead of asset: {path}. Fetch its real content before building.")
    return f


def check_source(root):
    files = {"project.godot", "main.tscn", "export_presets.cfg", "README.md",
             "code/main.gd", "art/audio/CREDITS.txt", "notices/Godot-license.txt",
             "notices/Godot-third-party.txt", "notices/NotoSans-OFL.txt", "notices/PolyHaven.txt"}
    for p in [root / "project.godot", root / "main.tscn",
              *sorted((root / "code").rglob("*.gd")), *sorted((root / "shaders").rglob("*.gdshader*"))]:
        if not p.is_file():
            fail(f"Missing entry point or source: {p}")
        if p.suffix == ".uid":
            continue
        for ref in REF.findall(p.read_text(encoding="utf-8")):
            if "%" not in ref and not ref.endswith("/"):
                files.add(ref)
    files.update(f"art/audio/{key}.ogg" for key in AUDIO)
    files.update(f"art/audio/station_foley/{key}.wav" for key in ["brake", "haul", "slip", "spout"])
    for name in sorted(files | ASSETS.keys()):
        f = asset(root, name)
        if name in ASSETS and f.stat().st_size != ASSETS[name]:
            fail(f"{name}: got {f.stat().st_size} bytes; simulation expects {ASSETS[name]}.")
        if name.endswith(".ogg"):
            with f.open("rb") as stream:
                if stream.read(4) != b"OggS":
                    fail(f"Not an Ogg stream: {name}")
    print(f"OK: {len(files | ASSETS.keys())} required source assets/resources, including raw wave volumes.")


def verify_package(exe, pck):
    with exe.open("rb") as fp:
        if fp.read(2) != b"MZ":
            fail("Export is not a native Windows executable.")
        fp.seek(0x3c)
        pos = int.from_bytes(fp.read(4), "little")
        if not (0x40 <= pos <= exe.stat().st_size - 26):
            fail("Invalid PE header offset.")
        fp.seek(pos)
        if fp.read(6) != b"PE\x00\x00\x64\x86":
            fail("Export is not an x86-64 Windows PE.")
        fp.seek(pos + 24)
        if fp.read(2) != b"\x0b\x02":
            fail("Export lacks a PE32+ optional header.")
    with pck.open("rb") as fp:
        if fp.read(4) != b"GDPC" or pck.stat().st_size < 64:
            fail("Aurora.pck missing, truncated or not a Godot pack.")


def run(label, command, cwd, logs, timeout):
    console = logs / (label + ".console.txt")
    engine = logs / (label + ".godot.log")
    # Arguments work for the editor, export templates and the Windows binary.
    cmd = [str(command[0]), "--log-file", str(engine), *map(str, command[1:])]
    print(f"Running {label} ...", flush=True)
    with console.open("wb") as out:
        try:
            proc = subprocess.run(cmd, cwd=cwd, stdout=out, stderr=subprocess.STDOUT,
                                  timeout=timeout, check=False)
        except subprocess.TimeoutExpired:
            fail(f"{label} timed out after {timeout}s; see {console}")
    captured = console.read_text(encoding="utf-8", errors="replace")
    if engine.exists():
        captured += "\n" + engine.read_text(encoding="utf-8", errors="replace")
    error = ERR.search(captured)
    if proc.returncode or error:
        first = captured[error.start():].splitlines()[0].strip() if error else ""
        fail(f"{label} failed ({proc.returncode}): {first}; see {logs}")
    if "Godot Engine v" not in captured:
        fail(f"{label}: no Godot startup banner captured; see {logs}")
    print(f"OK: {label}")


def checksum(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("mode", choices=("check", "smoke", "release"))
    p.add_argument("--project", type=Path, default=ROOT)
    p.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    p.add_argument("--out", type=Path, help="New empty directory outside the source tree (required for smoke/release)")
    p.add_argument("--allow-engine-mismatch", action="store_true", help="Development source smoke ONLY, never release")
    p.add_argument("--timeout", type=int, default=900, help="Maximum seconds per engine process")
    a = p.parse_args()
    root = a.project.resolve()
    check_source(root)
    if a.mode == "check":
        return
    if a.timeout <= 0:
        fail("--timeout must be positive.")
    if a.mode == "release" and a.allow_engine_mismatch:
        fail("Production export requires exact editor and template versions.")
    godot = shutil.which(a.godot)
    if not godot:
        fail(f"Cannot find Godot editor: {a.godot!r}")
    godot = str(Path(godot).resolve())
    version = subprocess.run([godot, "--version"], capture_output=True, text=True,
                             timeout=30, check=True).stdout.strip()
    print("Editor:", version)
    if not re.match(r"^4\.7\.2\.stable(?:\.|$)", version) and not a.allow_engine_mismatch:
        fail(f"Expected {PINNED}.stable; install its matching official editor and export templates.")
    if a.out is None:
        fail("--out must name a fresh directory outside the source checkout.")
    out = a.out.resolve()
    if out == root or root in out.parents or (out.exists() and (not out.is_dir() or any(out.iterdir()))):
        fail("Output must be empty and outside the project (no stale exports or recursive imports).")
    out.mkdir(parents=True, exist_ok=True)
    logs = out / "logs"
    logs.mkdir()
    smoke = ["--headless", "--audio-driver", "Dummy", "--fixed-fps", "60", "--quit-after", "180", "--", "--qa"]
    run("01-import", [godot, "--headless", "--path", root, "--import"], root, logs, a.timeout)
    run("02-source", [godot, "--path", root, *smoke], root, logs, a.timeout)
    if a.mode == "smoke":
        return
    stage = out / "Aurora-Windows-x64"
    stage.mkdir()
    exe, pck = stage / "Aurora.exe", stage / "Aurora.pck"
    run("03-export", [godot, "--headless", "--path", root,
                      "--export-release", PRESET, exe], root, logs, a.timeout)
    verify_package(exe, pck)
    # cwd has no project.godot: loads the actual packed scene/resources, not a source fallback.
    run("04-packed", [godot, "--main-pack", pck, *smoke], stage, logs, a.timeout)
    if os.name == "nt":
        run("05-windows", [exe, *smoke], stage, logs, a.timeout)
    else:
        print("Native Windows executable NOT run: host is not Windows.")
    shutil.copy2(root / "README.md", stage / "README.md")
    shutil.copytree(root / "notices", stage / "notices")
    shutil.copy2(root / "art/audio/CREDITS.txt", stage / "notices" / "Audio-CREDITS.txt")
    listing = "".join(f"{checksum(f)}  {f.relative_to(stage).as_posix()}\n"
                      for f in sorted(stage.rglob("*")) if f.is_file())
    (stage / "SHA256SUMS.txt").write_text(listing, encoding="utf-8")
    print(f"Validated native package: {stage}\nHeadless checks do not validate Vulkan or visual quality.")


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, subprocess.SubprocessError) as exc:
        print(f"FAILED: {exc}", file=sys.stderr)
        sys.exit(1)
