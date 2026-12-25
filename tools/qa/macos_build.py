#!/usr/bin/env python3
"""Build a local-testing macOS universal Aurora.app, with verified ad-hoc signatures."""
import argparse
import hashlib
import mmap
import os
from pathlib import Path
import plistlib
import re
import shutil
import stat
import struct
import subprocess
import sys
import zipfile

from native_build import PINNED, check_source, checksum, fail, run

ROOT = Path(__file__).resolve().parents[2]
PRESET = "macOS Universal"
BUNDLE = "com.neototem.aurora"
ARCHES = {0x01000007: "x86_64", 0x0100000C: "arm64"}


def require(condition, message):
    if not condition:
        fail(message)


def digest(data, kind):
    return {1: hashlib.sha1, 2: hashlib.sha256, 3: hashlib.sha256,
            4: hashlib.sha384}[kind](data).digest()


def code_signature(image, start, length):
    """Check Mach-O ad-hoc signature metadata and every code-page hash."""
    require(image[start:start + 4] == b"\xcf\xfa\xed\xfe", "Expected 64-bit little-endian Mach-O slice")
    cpu, _, filetype, ncmds, cmdsize = struct.unpack_from("<5I", image, start + 4)
    require(cpu in ARCHES and filetype == 2, "Unknown/non-executable Mach-O slice")
    cursor = start + 32
    endcmds = cursor + cmdsize
    require(endcmds <= start + length, "Truncated Mach-O load commands")
    sig = None
    for _ in range(ncmds):
        require(cursor + 8 <= endcmds, "Truncated Mach-O command")
        cmd, size = struct.unpack_from("<II", image, cursor)
        require(size >= 8 and cursor + size <= endcmds, "Invalid Mach-O command length")
        if cmd == 0x1D:  # LC_CODE_SIGNATURE
            require(size >= 16, "Truncated LC_CODE_SIGNATURE")
            sig = struct.unpack_from("<II", image, cursor + 8)
        cursor += size
    require(sig is not None, f"{ARCHES[cpu]} has no embedded code signature")
    off, size = sig
    require(off + size <= length and size >= 12, "Truncated signature")
    pos = start + off
    magic, total, entries = struct.unpack_from(">3I", image, pos)
    require(magic == 0xFADE0CC0 and 12 + entries * 8 <= total <= size,
            "Invalid code signature SuperBlob")
    directories = []
    for i in range(entries):
        slot, delta = struct.unpack_from(">II", image, pos + 12 + i * 8)
        require(delta + 8 <= total, "Invalid signature slot")
        at = pos + delta
        item, item_size = struct.unpack_from(">II", image, at)
        require(delta + item_size <= total, "Truncated signature blob")
        if item != 0xFADE0C02:
            continue
        require(item_size >= 44, "Truncated CodeDirectory")
        _, _, _, flags, hash_offset, _, special, count, limit, hs, kind, _, page_log = struct.unpack_from(
            ">9I4B", image, at)
        require(flags & 2, f"{ARCHES[cpu]} is not ad-hoc signed")
        require(kind in (1, 2, 3, 4) and 0 < hs <= 48 and page_log <= 20,
                "Unsupported CodeDirectory hash/page size")
        page = (1 << page_log) if page_log else limit
        require(0 < limit <= off and count == (limit + page - 1) // page,
                "Invalid CodeDirectory code limit or page count")
        require(hash_offset >= special * hs and hash_offset + count * hs <= item_size,
                "Truncated CodeDirectory hashes")
        for j in range(count):
            p = start + j * page
            h = digest(image[p:start + min(limit, (j + 1) * page)], kind)[:hs]
            hpos = at + hash_offset + j * hs
            require(h == image[hpos:hpos + hs],
                    f"{ARCHES[cpu]} code signature hash mismatch at page {j}")
        directories.append((kind, count))
    require(directories, f"{ARCHES[cpu]} has no verified CodeDirectory")
    print(f"OK: {ARCHES[cpu]} ad-hoc signature and code pages {directories}")
    return cpu


def inspect_universal(executable):
    require(executable.is_file(), "Bundle executable is missing")
    require(executable.stat().st_mode & stat.S_IXUSR, "Bundle executable is not executable")
    with executable.open("rb") as f, mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) as data:
        magic, count = struct.unpack_from(">II", data)
        require(magic in (0xCAFEBABE, 0xCAFEBABF) and count == 2,
                "Expected exactly two slices in universal Mach-O")
        step = 20 if magic == 0xCAFEBABE else 32
        fmt = ">5I" if step == 20 else ">IIQQII"
        seen = set()
        ranges = []
        for i in range(count):
            arch = struct.unpack_from(fmt, data, 8 + i * step)
            cpu, _, offset, size = arch[:4]
            require(cpu in ARCHES and offset >= 8 + step * count
                    and size > 32 and offset + size <= len(data), "Bad fat Mach-O slice")
            require(all(offset + size <= a or b <= offset for a, b in ranges),
                    "Overlapping fat Mach-O slices")
            ranges.append((offset, offset + size))
            require(code_signature(data, offset, size) == cpu, "Fat/Mach-O CPU mismatch")
            seen.add(cpu)
        require(seen == set(ARCHES), "Missing Intel or Apple Silicon architecture")


def inspect_app(app):
    contents = app / "Contents"
    with (contents / "Info.plist").open("rb") as f:
        info = plistlib.load(f)
    require(info.get("CFBundlePackageType") == "APPL", "Not a macOS application bundle")
    require(info.get("CFBundleIdentifier") == BUNDLE, "Unexpected bundle identifier")
    name = info.get("CFBundleExecutable", "")
    require(name and name == Path(name).name, "Invalid CFBundleExecutable")
    exe = contents / "MacOS" / name
    inspect_universal(exe)
    pck = contents / "Resources" / (name + ".pck")
    require(pck.is_file() and pck.stat().st_size > 64, "Missing packed game")
    with pck.open("rb") as f:
        require(f.read(4) == b"GDPC", "Wrong PCK magic")
    with (contents / "_CodeSignature" / "CodeResources").open("rb") as f:
        seal = plistlib.load(f)
    entry = seal.get("files2", {}).get("Resources/" + pck.name, {})
    require(isinstance(entry, dict) and entry.get("hash2") == bytes.fromhex(checksum(pck)),
            "PCK is not covered by the bundle's SHA256 resource seal")
    print("OK: Info.plist, universal Mach-O, executable mode, ad-hoc metadata, resource seal and PCK")
    print("Bundle minimum macOS:", info.get("LSMinimumSystemVersionByArchitecture",
                                             info.get("LSMinimumSystemVersion")))
    return exe, pck


def archive(stage, output, executable):
    # Preserve permissions and symlinks (e.g. framework Version/Current) in Unix ZIP entries.
    with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=3) as z:
        for p in sorted(stage.rglob("*")):
            rel = p.relative_to(stage).as_posix()
            if p.is_symlink():
                target = os.readlink(p)
                resolved = (p.parent / target).resolve()
                require(not os.path.isabs(target) and stage in resolved.parents,
                        f"Unexpected external symlink: {rel}")
                entry = zipfile.ZipInfo(rel)
                entry.create_system = 3
                entry.external_attr = (stat.S_IFLNK | 0o777) << 16
                z.writestr(entry, target)
            else:
                z.write(p, rel)
    with zipfile.ZipFile(output) as z:
        require(z.testzip() is None, "ZIP CRC verification failed")
        entry = z.getinfo(executable.relative_to(stage).as_posix())
        require(entry.create_system == 3 and ((entry.external_attr >> 16) & stat.S_IXUSR),
                "ZIP lost the macOS executable mode")
        print(f"OK: ZIP CRCs for {len(z.namelist())} entries, Unix execution mode preserved")


START = """AURORA 2.0 ULTIMATE MARINE — macOS
Apple Silicon (arm64) та Intel (x86_64), універсальна .app

1. Розпакуйте ZIP в окрему теку за допомогою Archive Utility.
2. Відкрийте Aurora.app. Не переміщуйте й не змінюйте файли всередині .app.
3. Для найкращої сумісності потрібні macOS 13+ і GPU, що підтримує
   сучасний рендерер Godot. На слабкому GPU перемкніть якість клавішею Q.
   Для старту в Economy закрийте гру й у теці з Aurora.app виконайте:
     open ./Aurora.app --args -- --economy
4. Браузер, редактор Godot та інтернет для гри не потрібні.

A/D або стрілки — поворот; W/S або вгору/вниз — вітрила.
Миша — огляд, колесо — масштаб. C — камера; T — освітлення;
1/2/3 — погода; Q — якість; H — прилади; M — звук;
Esc — пауза. Детальніше, включно з геймпадом, у README.md.

Це локальна тестова збірка, підписана Godot ad-hoc, НЕ Apple Developer ID,
НЕ нотаризована Apple. Gatekeeper може не дозволити відкриття.
Для звичайного поширення потрібен власник Developer ID, підпис і
нотаризація на Mac (не вимикайте Gatekeeper). Реальний запуск і GPU
на macOS потрібно перевірити окремо; перевірено формат універсального
пакета, структурний ad-hoc підпис та запуск його PCK у Godot.
Ліцензії й кредити — notices; контрольні суми — SHA256SUMS.txt.
"""


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--project", type=Path, default=ROOT)
    p.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--timeout", type=int, default=900)
    p.add_argument("--revision", default="", help="Verified source commit label for packaging")
    a = p.parse_args()
    root, out = a.project.resolve(), a.out.resolve()
    check_source(root)
    require(a.timeout > 0, "Positive timeout required")
    if a.revision:
        require(re.fullmatch(r"[a-fA-F0-9]{7,40}", a.revision), "Invalid revision label")
    godot = shutil.which(a.godot)
    require(godot, f"Cannot find Godot editor: {a.godot}")
    godot = str(Path(godot).resolve())
    version = subprocess.run([godot, "--version"], capture_output=True, text=True,
                             check=True, timeout=30).stdout.strip()
    require(re.match(r"^4\.7\.2\.stable(?:\.|$)", version),
            f"Use exact Godot {PINNED}.stable editor + templates (got {version})")
    require(out != root and root not in out.parents and
            (not out.exists() or (out.is_dir() and not any(out.iterdir()))),
            "--out must be a fresh directory outside source checkout")
    out.mkdir(parents=True, exist_ok=True)
    logs = out / "logs"
    logs.mkdir()
    stage = out / "macOS-package"
    stage.mkdir()
    app = stage / "Aurora.app"
    smoke = ["--headless", "--audio-driver", "Dummy", "--fixed-fps", "60",
             "--quit-after", "180", "--", "--qa"]
    run("01-import", [godot, "--headless", "--path", root, "--import"], root, logs, a.timeout)
    run("02-source", [godot, "--path", root, *smoke], root, logs, a.timeout)
    run("03-export-macos", [godot, "--headless", "--path", root,
                             "--export-release", PRESET, app], root, logs, a.timeout)
    exe, pck = inspect_app(app)
    run("04-packed", [godot, "--main-pack", pck, *smoke], stage, logs, a.timeout)
    if sys.platform == "darwin":
        run("05-native-macos", [exe, *smoke], stage, logs, a.timeout)
    else:
        print("macOS executable NOT run: host is not macOS.")
    shutil.copy2(root / "README.md", stage / "README.md")
    shutil.copytree(root / "notices", stage / "notices")
    shutil.copy2(root / "art/audio/CREDITS.txt", stage / "notices" / "Audio-CREDITS.txt")
    (stage / "START_HERE_uk.txt").write_text(
        START + (f"\nКоміт джерела: {a.revision}\n" if a.revision else ""), encoding="utf-8")
    sums = "".join(f"{checksum(f)}  {f.relative_to(stage).as_posix()}\n"
                   for f in sorted(stage.rglob("*")) if f.is_file() and not f.is_symlink())
    (stage / "SHA256SUMS.txt").write_text(sums, encoding="utf-8")
    suffix = "-" + a.revision[:8] if a.revision else ""
    output = out / ("Aurora-2.0-Ultimate-Marine-macOS-universal" + suffix + ".zip")
    archive(stage, output, exe)
    hashed = checksum(output)
    output.with_suffix(".zip.sha256").write_text(hashed + "  " + output.name + "\n", encoding="ascii")
    print(f"Verified ZIP: {output} ({output.stat().st_size} bytes), SHA256 {hashed}")


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, ValueError, KeyError, struct.error, subprocess.SubprocessError) as exc:
        print(f"FAILED: {exc}", file=sys.stderr)
        sys.exit(1)
