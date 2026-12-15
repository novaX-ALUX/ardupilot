"""Native Windows objcopy regression with synthetic bytes; no firmware build."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest

ENGINE = Path(__file__).resolve().parent


@unittest.skipUnless(sys.platform == "cygwin", "requires Cygwin and Windows ARM GCC")
class WindowsPackageTest(unittest.TestCase):
    def test_native_objcopy_absolute_paths_and_combined_bytes(self):
        from intelhex import IntelHex
        with TemporaryDirectory(prefix="novax Windows package ") as directory:
            root = Path(directory)
            engine = root / "ap/Tools/novax"
            engine.mkdir(parents=True)
            for name in ("paths.sh", "package_fw.sh"):
                shutil.copyfile(ENGINE / name, engine / name)
            board = root / "gnss/AP-RTK_Test/firmware"
            (board / "ardupilot").mkdir(parents=True)
            (board / "ardupilot/hwdef.dat").touch()
            (board / "VERSION").write_text("0.1.0\n")
            boot_dir = root / "ap/Tools/bootloaders"
            boot_dir.mkdir()
            boot = bytes(range(16))
            app = b"Windows native fixture\x00\xff"
            (boot_dir / "AP-RTK_Test_bl.bin").write_bytes(boot)
            app_dir = root / "ap/build/AP-RTK_Test/bin"
            app_dir.mkdir(parents=True)
            (app_dir / "AP_Periph.bin").write_bytes(app)
            result = subprocess.run([
                "bash", "-c", 'set -e; source "$1/toolchain.sh"; '
                'arm-none-eabi-objcopy -I binary -O elf32-littlearm --change-addresses 0x08020000 '
                '"$(cygpath -am "$3")" "$(cygpath -am "$4")"; '
                'exec bash "$2/package_fw.sh" AP-RTK_Test AP_Periph',
                "windows-package-test", str(ENGINE), str(engine),
                str(app_dir / "AP_Periph.bin"), str(app_dir / "AP_Periph")
            ], env=dict(os.environ, NOVAX_PRODUCT_ROOT=str(root / "gnss")), capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            combined = IntelHex(str(board / "releases/ardupilot/AP-RTK_Test-v0.1.0_with_bl.hex"))
            self.assertEqual(bytes(combined.tobinarray(start=0x08000000, size=len(boot))), boot)
            self.assertEqual(bytes(combined.tobinarray(start=0x08020000, size=len(app))), app)


if __name__ == "__main__":
    unittest.main(verbosity=2)
