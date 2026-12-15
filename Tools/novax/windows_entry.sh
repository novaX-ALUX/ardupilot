#!/usr/bin/env bash
set -euo pipefail
export PATH="/usr/bin:/bin:$PATH"
[[ "$(uname -s)" == CYGWIN* ]] || { echo 'Run this entry point with Windows Cygwin.' >&2; exit 1; }
ENGINE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AP_VENV="$(cygpath -au "${NOVAX_AP_PYTHON_ROOT:-${LOCALAPPDATA:?}/novaX/venvs/ardupilot-cygwin39}")"
if [[ -x "$AP_VENV/bin/python3" ]]; then export PATH="$AP_VENV/bin:$PATH"; fi
export NOVAX_PRODUCT_ROOT="$(cygpath -au "${NOVAX_PRODUCT_ROOT:?Product root required}")"
if [[ -n "${NOVAX_AP_ROOT:-}" ]]; then export NOVAX_AP_ROOT="$(cygpath -au "$NOVAX_AP_ROOT")"; fi
if [[ -n "${NOVAX_AP_BUILD_DIR:-}" ]]; then export NOVAX_AP_BUILD_DIR="$(cygpath -au "$NOVAX_AP_BUILD_DIR")"; fi
if [[ -n "${NOVAX_RELEASE_DIR:-}" ]]; then export NOVAX_RELEASE_DIR="$(cygpath -au "$NOVAX_RELEASE_DIR")"; fi
source "$ENGINE_DIR/toolchain.sh"
if [[ "${1:-}" == --check-environment ]]; then
    for command in git make flock ar nm python3; do command -v "$command"; done
    "$AP_SDK/bin/arm-none-eabi-gcc" --version | head -n 1
    PYTHONPATH="$ENGINE_DIR/../../modules/mavlink" python3 -c 'import sys, em, serial, lxml.etree, pexpect, intelhex, dronecan; from pymavlink.generator import mavgen; print("Python:", sys.executable); assert sys.platform == "cygwin", "Cygwin Python required"; assert em.__version__.startswith("3."), "ArduPilot needs empy < 4"; print("ArduPilot Python dependencies and pinned MAVLink generator OK")'
    echo "Windows/Cygwin environment OK; SDK=$AP_SDK"
    exit 0
fi
exec bash "$ENGINE_DIR/build_ap.sh" "$@"
