#!/usr/bin/env python3
"""Aurora player-view render gate, Python 3.9+ standard library. See docs/foundation-perf.md."""
import argparse
import datetime as dt
import hashlib
import html
import json
import math
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
from urllib.parse import quote

HERE = Path(__file__).resolve().parent
ROUTES = ["day-hull", "dawn-glitter-from-bow", "shoal-from-bow", "squall-at-helm", "lanterns-at-night"]
SHOTS = ROUTES + ["manual-sheet-HUD", "shoal-frozen-on", "shoal-frozen-off"]
DECK_SHOTS = ["deck/calm", "deck/fresh", "deck/storm", "deck/storm-no-salt"]
KEYS = ["adapter", "adapter_vendor", "driver", "api_version", "renderer", "viewport_px",
        "os", "os_version", "cpu", "tier", "vsync_mode", "max_fps", "engine", "sample_frames", "warmup_frames", "target_fps", "sim_dt", "system_physical_memory_bytes"]
ERROR = re.compile(r"^\s*(?:(?:(?:SCRIPT|SHADER|USER) )?ERROR|FATAL(?: ERROR)?|E \d+:|ERROR: Condition)", re.I)
WARN = re.compile(r"^\s*(?:(?:SHADER )?WARNING|W \d+:)", re.I)
ESC = re.compile(r"\x1b\[[0-9;]*m")


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def git(repo, *args):
    if not shutil.which("git"):
        return None
    p = subprocess.run(["git", "-C", str(repo), *args], stdout=subprocess.PIPE,
                       stderr=subprocess.DEVNULL, text=True, encoding="utf8", errors="replace")
    return p.stdout.strip() if p.returncode == 0 else None


def distribution(seq):
    xs = sorted(float(x) for x in seq)
    if not xs or not all(math.isfinite(x) and x > 0 for x in xs):
        return None
    # Nearest rank; raw samples retained for a different estimator.
    def q(p):
        return round(xs[math.ceil(p * len(xs)) - 1], 4)
    return {"n": len(xs), "p50": q(.50), "p95": q(.95), "p99": q(.99), "max": q(1.0),
            "over_16_67_ms": sum(x > 1000 / 60 for x in xs), "over_33_33_ms": sum(x > 1000 / 30 for x in xs)}


def png_size(path):
    with path.open("rb") as f:
        hdr = f.read(24)
    if len(hdr) != 24 or hdr[:8] != b"\x89PNG\r\n\x1a\n" or hdr[12:16] != b"IHDR":
        raise ValueError("invalid capture: " + path.name)
    return list(struct.unpack(">II", hdr[16:24]))


def run_engine(engine, repo, out, name, flags, env, marker=None):
    log = out / (name + ".engine.log")
    args = [engine, "--path", str(repo), "--log-file", str(log)] + flags
    print("Running " + name, flush=True)
    console = out / (name + ".console.log")
    with console.open("w", encoding="utf8") as stream:
        proc = subprocess.run(args, cwd=repo, stdout=stream, stderr=subprocess.STDOUT, env=env, timeout=1200)
    raw = (log.read_text("utf8", errors="replace") if log.exists() else "") + "\n" + console.read_text("utf8", errors="replace")
    lines = ESC.sub("", raw).splitlines()
    warnings = sorted({v for v in lines if WARN.match(v)})
    errors = sorted({v for v in lines if ERROR.match(v) or
                     (WARN.match(v) and re.search("shader|pipeline|GPU wake unavailable", v, re.I))})
    if proc.returncode or errors or (marker and marker not in raw):
        raise RuntimeError(f"{name}: exit {proc.returncode}, errors={errors[:3]}; inspect {console.name} and {log.name}")
    return warnings


def gallery(out, old, report):
    def image_at(base, shot):
        p = base / (shot + ".png")
        if not p.is_file():
            return "not recorded"
        try:
            link = quote(Path(os.path.relpath(p, out)).as_posix(), safe="/.")
        except ValueError:  # Different Windows drives; the gallery remains local.
            link = p.as_uri()
        return f'<a href="{html.escape(link, quote=True)}"><img loading="lazy" src="{html.escape(link, quote=True)}"></a>'
    rows = []
    for s in report["png_sha256"]:
        imgs = ([image_at(old, s)] if old else []) + [image_at(out, s)]
        rows.append("<tr><th>" + s + "</th>" + "".join("<td>" + x + "</td>" for x in imgs) + "</tr>")
    notice = "Manual visual inspection required; differences are not a pass/fail pixel score."
    txt = ('<!doctype html><meta charset="utf-8"><title>Aurora player-camera comparison</title>'
           '<style>body{background:#14232b;color:#edf5f4;font:15px system-ui}img{width:100%}th{text-align:left}td{width:43%}</style>'
           '<h1>Aurora player-camera evidence</h1><p>' + notice + '</p><table><tr><th>Scene</th>'
           + ("<th>Reference</th>" if old else "") + "<th>Current</th></tr>" + "".join(rows) + "</table>")
    (out / "compare.html").write_text(txt, encoding="utf8")


def main(argv=None):
    a = argparse.ArgumentParser(description=__doc__)
    a.add_argument("--godot", default=os.environ.get("GODOT", "godot"), help="official 4.7.2 editor executable")
    a.add_argument("--project", type=Path, default=HERE.parents[1], help="exact source checkout to run")
    a.add_argument("--out", type=Path, required=True, help="new directory outside the checkout")
    a.add_argument("--tier", type=int, choices=(0, 1, 2), default=0)
    a.add_argument("--resolution", default="1280x720")
    a.add_argument("--fullscreen", action="store_true", help="measure full drawable pixel size on the actual display; ignores window resolution")
    a.add_argument("--target-fps", type=int, choices=(30, 60), default=30, help="fixed simulation work per rendered frame: two 60Hz steps at 30, one at 60")
    a.add_argument("--compare", type=Path, help="prior native run directory on the same machine")
    a.add_argument("--deck-proof", action="store_true", help="also run the separate High-tier frozen overwashed-rail probe")
    a.add_argument("--route-only", action="store_true", help="headless CPU/input rehearsal; no native evidence or timing")
    args = a.parse_args(argv)
    if not re.fullmatch(r"[1-9]\d{1,4}x[1-9]\d{1,4}", args.resolution):
        a.error("use WIDTHxHEIGHT")
    if args.route_only and (args.compare or args.deck_proof or args.fullscreen):
        a.error("route-only has no native comparison, fullscreen or deck proof")
    repo = args.project.resolve()
    if not (repo / "project.godot").is_file():
        a.error("pass the checkout containing Aurora's project.godot")
    out = args.out.resolve()
    if out == repo or repo in out.parents or out.exists():
        a.error("--out must be a new directory outside the source checkout")
    engine = shutil.which(str(args.godot)) or str(Path(args.godot).resolve())
    version = subprocess.check_output([engine, "--version"], text=True, timeout=60).strip()
    if not version.startswith("4.7.2.stable.official.ed1daf0bf"):
        a.error("expected official Godot 4.7.2 ed1daf0bf, got " + version)
    out.mkdir(parents=True, exist_ok=False)
    untracked = git(repo, "ls-files", "--others", "--exclude-standard")
    source = {"git_head": git(repo, "rev-parse", "HEAD"), "tracked_dirty": git(repo, "status", "--porcelain", "-uno"),
              "untracked_count_before_import":len(untracked.splitlines()) if untracked is not None else None,
              "frames_script_sha256":sha(HERE / "foundation_frames.gd"), "runner_sha256":sha(Path(__file__)),
              "engine_version":version, "utc":dt.datetime.now(dt.timezone.utc).isoformat()}
    (out / "source.json").write_text(json.dumps(source, indent=2), encoding="utf8")
    env = {**os.environ, "AURORA_FOUNDATION_OUT": str(out)}
    warnings = run_engine(engine, repo, out, "import", ["--headless", "--editor", "--import"], env)
    opts = ["--audio-driver", "Dummy"]
    if args.route_only:
        opts += ["--headless"]
    else:
        opts += ["--rendering-method", "forward_plus", "--disable-vsync"]
        opts += ["--fullscreen"] if args.fullscreen else ["--windowed", "--resolution", args.resolution]
    flags = opts + ["--script", str(HERE / "foundation_frames.gd"), "--", "--qa", f"--tier={args.tier}", f"--target-fps={args.target_fps}"]
    if args.route_only:
        flags.append("--route-only")
    warnings += run_engine(engine, repo, out, "route", flags, env,
                           "FOUNDATION_ROUTE_ONLY" if args.route_only else "FOUNDATION_NATIVE_RECORDED")
    data = json.loads((out / "routes.json").read_text("utf8"))
    if data["issues"] or [r["route"] for r in data["routes"]] != ROUTES:
        raise RuntimeError("missing/failed deterministic route")
    if args.route_only:
        if data["mode"] != "route-only" or any("frame_ms" in r for r in data["routes"]):
            raise RuntimeError("route-only mixed with graphics/timing")
        print("ROUTE ONLY: CPU/input checkpoints passed. NO hardware visual or timing evidence."); return 0
    if data["mode"] != "native-fixed-work":
        raise RuntimeError("not a native record")
    if args.deck_proof:
        deck = out / "deck"; deck.mkdir()
        # Existing precisely aligned salt-film A/B uses its authored High tier;
        # deliberately separate from timings and requested route quality.
        warnings += run_engine(engine, repo, out, "deck", opts + ["--script", "res://tools/qa/deck_overwash_capture.gd", "--", "--qa"],
                               {**env, "AURORA_DECK_PROOF": str(deck)}, "OVERWASH_FRAME storm")
    summary = {k:data[k] for k in KEYS}
    summary.update({"source":source,"warnings":sorted(set(warnings)),"timings":{},"png_sha256":{},"deck_probe_tier":2 if args.deck_proof else None})
    for shot in SHOTS + (DECK_SHOTS if args.deck_proof else []):
        p = out / (shot + ".png")
        if png_size(p) != data["viewport_px"]:
            raise RuntimeError("capture dimensions do not match the run: " + shot)
        summary["png_sha256"][shot] = sha(p)
    summary["renderer_memory_snapshot_bytes"] = {}
    summary["nominal_3d_px"] = {}
    for row in data["routes"]:
        name = row["route"]
        summary["renderer_memory_snapshot_bytes"][name] = row["renderer_memory_snapshot_bytes"]
        summary["nominal_3d_px"][name] = row["nominal_3d_px"]
        if len(row["frame_ms"]) != data["sample_frames"] or not distribution(row["frame_ms"]):
            raise RuntimeError("invalid timed sample count or duration: " + name)
        summary["timings"][name] = {key:distribution(row[key]) for key in ("frame_ms","root_view_cpu_ms","root_view_gpu_ms")}
    summary["short_route_budget"] = {name: {"p95_within_target": value["frame_ms"]["p95"] <= 1000 / args.target_fps,
                                                              "p99_within_1_5_target": value["frame_ms"]["p99"] <= 1500 / args.target_fps}
                                     for name,value in summary["timings"].items()}
    old = args.compare.resolve() if args.compare else None
    if old:
        reference = json.loads((old / "summary.json").read_text("utf8"))
        mismatch = [k for k in KEYS if reference.get(k) != summary[k]]
        if reference["source"]["frames_script_sha256"] != source["frames_script_sha256"]:
            mismatch.append("route script")
        summary["comparison_settings_differ"] = mismatch
        if not mismatch:
            summary["paired_p95_ms_change"] = {n:round(t["frame_ms"]["p95"]-reference["timings"][n]["frame_ms"]["p95"],4)
                                                for n,t in summary["timings"].items()}
    (out / "summary.json").write_text(json.dumps(summary, indent=2, allow_nan=False), encoding="utf8")
    gallery(out, old, summary)
    print("NATIVE EVIDENCE RECORDED (not visual approval or sustained-FPS certification). Review compare.html, warnings and summary.json:", out)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, RuntimeError, subprocess.SubprocessError) as err:
        print("FOUNDATION FAILED:", err, file=sys.stderr)
        sys.exit(1)
