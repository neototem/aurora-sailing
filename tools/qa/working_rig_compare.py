"""Compare two *imported* revisions using the same Godot and same probe; no FPS claim."""
import argparse
import json
import os
from pathlib import Path
import re
from statistics import median
import subprocess
import tempfile

ROUTES = ("dry", "tack", "torn", "mat_pump", "restow")
LINE = re.compile(r"^WORKING_RIG (\w+) usec/240=(\[[\d, ]+\]) ns_loop/240=(\[[\d, ]*\]) sha256=([0-9a-f]{64})$", re.M)


def run(godot, project, script, home, parity):
    env = dict(os.environ, XDG_DATA_HOME=str(home / "data"),
               XDG_CONFIG_HOME=str(home / "config"), XDG_CACHE_HOME=str(home / "cache"))
    cmd = [godot, "--headless", "--audio-driver", "Dummy", "--path", str(project),
           "--script", str(script), "--", "--qa"]
    if parity:
        cmd.append("--rig-full-parity")
    p = subprocess.run(cmd, env=env, text=True, stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT, timeout=180)
    rows = LINE.findall(p.stdout)
    if (p.returncode or "ERROR:" in p.stdout or "WARNING:" in p.stdout or
            [x[0] for x in rows] != list(ROUTES)):
        raise RuntimeError(p.stdout[-5000:])
    return {r: (json.loads(us), json.loads(ns), sig) for r, us, ns, sig in rows}


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("godot")
    cli.add_argument("base", type=Path)
    cli.add_argument("candidate", type=Path)
    cli.add_argument("--pairs", type=int, default=4)
    args = cli.parse_args()
    if args.pairs < 2:
        cli.error("use at least two pairs to alternate process order")
    projects = [args.base.resolve(), args.candidate.resolve()]
    script = Path(__file__).with_name("working_rig_cost.gd").resolve()
    groups = [{r: [] for r in ROUTES} for _ in projects]
    cpu_groups = [{r: [] for r in ROUTES} for _ in projects]
    signatures = {}
    with tempfile.TemporaryDirectory() as folder:
        for trial in range(args.pairs + 1):
            parity = trial == args.pairs
            for side in ([0, 1] if trial % 2 == 0 else [1, 0]):
                rows = run(args.godot, projects[side], script,
                           Path(folder) / f"{trial}-{side}", parity)
                for route, (batches, cpu, sig) in rows.items():
                    if signatures.setdefault((parity, route), sig) != sig:
                        raise RuntimeError(f"rig state parity mismatch: {route}, trial {trial}")
                    if not parity:
                        groups[side][route].extend(x / 240. for x in batches)
                        cpu_groups[side][route].extend(x / 240000. for x in cpu)
                print(f'passed {"full-frame parity" if parity else "timed"} trial={trial} side={side}',flush=True)
    for r in ROUTES:
        if all(g[r] for g in cpu_groups):
            a, b = [median(g[r]) for g in cpu_groups]
            print(f"{r}: matched loop scheduled CPU us/step {a:.2f} -> {b:.2f}, {(1-b/a)*100:+.1f}% reduction")
        left, right = [median(g[r]) for g in groups]
        print(f"{r}: median usec/update {left:.2f} -> {right:.2f}, "
              f"{(1-right/left)*100:+.1f}% reduction; "
              f"{len(groups[0][r])} batches per side; full state {signatures[(True,r)]}")


if __name__ == "__main__":
    main()
