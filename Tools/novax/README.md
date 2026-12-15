# Shared novaX ArduPilot build tools

One independent ArduPilot checkout is shared by sibling `fc/` and `gnss/` repositories. `Tools/novax/` is the only build/sync/package implementation; product repositories contain thin entry points.

```text
workspace/
├─ fc/                  # novaX-ALUX/fc
├─ gnss/                # novaX-ALUX/gnss (private)
└─ _shared/ardupilot/    # novaX-ALUX/ardupilot, novax-workspace branch
```

This `novax-4.7` branch starts from upstream `Copter-4.7.3` (`d9c5097c3d8333435712ffed86bca8ce00c4bb46`) and sits next to the 4.6.3 checkout as `_shared/ardupilot-4.7/`; only boards whose `boards/<board>/metadata.yaml` has `source_tree: ../_shared/ardupilot-4.7` build on it (AF-H7E and AF-H7E CR). Patches 0003 and 0005 are not ported yet, see `patches-not-ported/README.md`. Existing local bootloader/GPS/signing changes are preserved uncommitted; their presence is not a reproducible release. No firmware assets are published by setup or tests.

For a **new, empty destination only**, clone the branch, then checkout the exact commit in the product's `ardupilot-source.json` before initializing recursive submodules. Never reset/pull over a dirty existing checkout.

```bash
git clone --branch novax-workspace https://github.com/novaX-ALUX/ardupilot.git _shared/ardupilot
# In a fresh checkout, select the product lock-file commit before this step:
git -C _shared/ardupilot submodule update --init --recursive
```

Local builds use **Windows, not WSL/Ubuntu**. Follow the [upstream Windows/Cygwin prerequisites](https://ardupilot.org/dev/docs/building-setup-windows-cygwin.html), with Cygwin Python 3.9 and **Windows ARM GCC 10.2.1 (10-2020-q4-major)**. FC and GNSS reuse one compiler installation. The Windows launcher searches the novaX user cache and the standard GNU Arm installation directory; `NOVAX_AP_SDK_ROOT` can select another existing Windows installation of the same version. Other GCC versions fail closed, including 10.3.1. Betaflight's SDK is separate.

Run from the workspace root in PowerShell:

```powershell
.\_shared\ardupilot\Tools\novax\setup_windows.ps1
.\fc\scripts\build_ap.ps1 -CheckEnvironment
.\gnss\scripts\build_ap.ps1 -CheckEnvironment
# Actual firmware builds, only when requested:
.\fc\scripts\build_ap.ps1 -Board AF-F4_nano -Vehicle copter
.\gnss\scripts\build_ap.ps1 -Board AP-RTK_G5H -Vehicle AP_Periph
```

`setup_windows.ps1` installs Python dependencies into `%LOCALAPPDATA%/novaX/venvs/ardupilot-cygwin39`, not the system Python. The MAVLink generator comes from the pinned `modules/mavlink` submodule. Apply reviewed novaX patches with the product's `scripts/apply_ap_patches.sh` in a **Cygwin** terminal before a first build; do not reapply or overwrite another session's work. The existing Linux installer remains for remote CI only; the Windows launcher does not call it or WSL.

When the existing Cygwin Python 3.9.16 lacks development headers/import libraries, setup verifies fixed Cygwin package SHA-512 hashes and extracts them into the novaX user cache for building `lxml`. It does not upgrade Cygwin or its Python. Enable Windows Developer Mode (or otherwise provide symlink privileges) for native symlinks: the Windows launcher uses `winsymlinks:nativestrict`, because native ARM tools cannot read Cygwin-only symlink files.

`-CheckEnvironment` only checks prerequisites; it does not configure, compile, flash or publish firmware. A passing check does not certify a full Windows firmware build.

`NOVAX_AP_ROOT` selects a different prepared checkout. `NOVAX_AP_BUILD_DIR` selects an isolated build output. Builds serialize access to this shared tree. Board versions remain independent; GNSS always uses `AP_Periph`.

Read-only regression: `python3 Tools/novax/test_paths.py` and `python3 Tools/novax/test_build_guards.py`. The latter checks family-specific F4/F7 DFU backup registers and rejects a bootloader helper that reports success without producing an image. Recursive submodules (including `CrashDebug/CrashCatcher`) are required by H7/F7 builds. Release approval, signing, hardware qualification and publishing remain separate gates.

`test_windows_package.py` additionally checks native Windows ARM objcopy with space-containing absolute paths and synthetic app/bootloader bytes, including valid combined HEX start-address records. Run it with the Cygwin virtual environment on PATH. It does not compile real firmware.
