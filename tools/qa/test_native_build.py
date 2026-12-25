from pathlib import Path
import struct
import tempfile
import unittest

import native_build as build


class PackageChecks(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.exe = self.root / "Aurora.exe"
        self.pck = self.root / "Aurora.pck"
        data = bytearray(512)
        data[:2] = b"MZ"
        struct.pack_into("<I", data, 0x3c, 128)
        data[128:134] = b"PE\x00\x00\x64\x86"
        struct.pack_into("<H", data, 128 + 24, 0x20b)
        self.exe.write_bytes(data)
        self.pck.write_bytes(b"GDPC" + bytes(96))

    def test_architecture(self):
        build.verify_package(self.exe, self.pck)
        data = bytearray(self.exe.read_bytes())
        data[132:134] = b"\x4c\x01"
        self.exe.write_bytes(data)
        with self.assertRaisesRegex(RuntimeError, "x86-64"):
            build.verify_package(self.exe, self.pck)

    def test_bad_offset_and_pack(self):
        self.pck.write_bytes(b"GDPC")
        with self.assertRaisesRegex(RuntimeError, "pack"):
            build.verify_package(self.exe, self.pck)
        self.exe.write_bytes(b"MZ" + bytes(15))
        with self.assertRaisesRegex(RuntimeError, "offset"):
            build.verify_package(self.exe, self.pck)

    def test_lfs_missing_empty(self):
        f = self.root / "model.res"
        for body in [None, b"", b"version https://git-lfs.github.com/spec/v1\noid sha256:0000\n"]:
            if body is not None:
                f.write_bytes(body)
            with self.subTest(body=body), self.assertRaises(RuntimeError):
                build.asset(self.root, "model.res")

    def test_log_scan(self):
        for s in ["SCRIPT ERROR: bad", "Shader stage\n  SHADER ERROR: invalid", "ERROR: missing texture",
                  "Parse Error: unexpected", "WARNING: Sound file missing: res://art/audio/wake.ogg"]:
            self.assertRegex(s, build.ERR)
        self.assertNotRegex("Godot Engine v4.7.2\n0 errors", build.ERR)


if __name__ == "__main__":
    unittest.main()
