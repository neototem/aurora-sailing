"""Compare unrounded navigation output, on the same Godot build/platform."""
import argparse
from pathlib import Path
import re
import subprocess
import tempfile


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--baseline", required=True, type=Path, help="Unchanged #81 game project")
    p.add_argument("--candidate", type=Path, default=Path(__file__).resolve().parents[2])
    p.add_argument("--godot", default="godot")
    args = p.parse_args()
    script = args.candidate.resolve() / "tools/qa/hold_liquid_navigation.gd"
    outputs = []
    with tempfile.TemporaryDirectory() as d:
        for i, project in enumerate([args.baseline, args.candidate]):
            cmd = [args.godot, "--headless", "--path", str(project.resolve()),
                   "--log-file", str(Path(d) / (str(i) + ".log")),
                   "--script", str(script), "--", "--dry-reference"]
            r = subprocess.run(cmd, capture_output=True, text=True, check=True, timeout=120)
            log = r.stdout + r.stderr
            marker = next((l for l in log.splitlines() if l.startswith("HOLD_DRY_TRACE ")), "")
            hashes = re.findall(r'"([0-9a-f]{64})"', marker)
            if "ERROR:" in log or len(hashes) != 3:
                raise SystemExit("Missing clean complete dry trace: " + log[-1500:])
            outputs.append(hashes)
    if outputs[0] != outputs[1]:
        raise SystemExit("Dry navigation changed: " + str(outputs))
    print("DRY_PARITY 18900 steps x 8 floats; 30/60/120 Hz: exact", outputs[0])


if __name__ == "__main__":
    main()
