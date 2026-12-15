#!/usr/bin/env bash
set -euo pipefail

ENGINE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="${NOVAX_PRODUCT_ROOT:?Set NOVAX_PRODUCT_ROOT to the FC or GNSS repository}"
BOARD_NAME="${1:-AF-F4_nano}"
VEHICLE="${2:-copter}"

source "${ENGINE_DIR}/paths.sh"
BOOTLOADER_DIR="${AP_ROOT}/Tools/bootloaders"
BIN_DIR="${AP_BUILD_DIR}/${BOARD_NAME}/bin"

case "${VEHICLE}" in
    copter)
        VEHICLE_BIN="arducopter"
        ;;
    plane)
        VEHICLE_BIN="arduplane"
        ;;
    rover)
        VEHICLE_BIN="ardurover"
        ;;
    sub)
        VEHICLE_BIN="ardusub"
        ;;
    tracker)
        VEHICLE_BIN="antennatracker"
        ;;
    blimp)
        VEHICLE_BIN="blimp"
        ;;
    AP_Periph)
        VEHICLE_BIN="AP_Periph"
        ;;
    *)
        echo "Unsupported vehicle target: ${VEHICLE}" >&2
        exit 1
        ;;
esac

mkdir -p "${RELEASE_DIR}"

# Output base name. FC vehicles keep waf's name (arducopter.apj ...) because
# release.sh renames them per tag/vehicle at publish time. AP_Periph boards
# instead get "<board>-v<version>" right here, so the file on disk already says
# WHICH product and WHICH version it is: every peripheral is built from the same
# AP_Periph target and would otherwise land as an identical "AP_Periph.apj"
# (AP-RTK_dual vs AP-RTK_G5H). Version source order mirrors build_ap.sh:
# NOVAX_VERSION env -> boards/<board>/VERSION -> repo VERSION -> dev.
if [[ "${VEHICLE}" == "AP_Periph" ]]; then
    NOVAX_VERSION="${NOVAX_VERSION:-$(cat "${BOARD_DIR}/VERSION" 2>/dev/null \
        || cat "${ROOT_DIR}/VERSION" 2>/dev/null || echo dev)}"
    NOVAX_VERSION="$(tr -d '[:space:]' <<< "${NOVAX_VERSION}")"
    OUT_BASE="${BOARD_NAME}-v${NOVAX_VERSION}"
    # stale unnamed copies from older packaging runs would make release.sh see a
    # second ".apj" and treat the board as multi-vehicle -- drop them.
    rm -f "${RELEASE_DIR}"/AP_Periph.apj "${RELEASE_DIR}"/AP_Periph.bin \
          "${RELEASE_DIR}"/AP_Periph.hex "${RELEASE_DIR}"/AP_Periph_with_bl.hex
else
    OUT_BASE="${VEHICLE_BIN}"
fi

copy_if_exists() {
    local src="$1"
    local dst="$2"
    if [[ -f "${src}" ]]; then
        cp -f "${src}" "${dst}"
    fi
}

copy_if_exists "${BOOTLOADER_DIR}/${BOARD_NAME}_bl.bin" "${RELEASE_DIR}/${BOARD_NAME}_bl.bin"
copy_if_exists "${BOOTLOADER_DIR}/${BOARD_NAME}_bl.hex" "${RELEASE_DIR}/${BOARD_NAME}_bl.hex"
copy_if_exists "${BOOTLOADER_DIR}/${BOARD_NAME}_bl.elf" "${RELEASE_DIR}/${BOARD_NAME}_bl.elf"
copy_if_exists "${BIN_DIR}/${VEHICLE_BIN}.apj" "${RELEASE_DIR}/${OUT_BASE}.apj"
copy_if_exists "${BIN_DIR}/${VEHICLE_BIN}.bin" "${RELEASE_DIR}/${OUT_BASE}.bin"
copy_if_exists "${BIN_DIR}/${VEHICLE_BIN}_with_bl.hex" "${RELEASE_DIR}/${OUT_BASE}_with_bl.hex"

# AP_Periph builds emit only .bin/.apj (no combined hex). Generate Intel HEX here:
# app-only, bootloader-only, and a combined bootloader+app hex.
#
# CRITICAL: build the hexes from the CONTIGUOUS .bin images, NOT from the ELF.
# objcopy -O ihex on the ELF omits records for inter-section padding bytes, so
# those addresses are left 0xFF (erased) when a programmer flashes the hex. But
# the app descriptor's CRC was computed by waf over the zero-filled .bin, so a
# hex-flashed app FAILS the bootloader's check_good_firmware() with BAD_CRC and
# NEVER boots (board stays in the bootloader / MAINTENANCE). The .bin is gap-free
# (padding = 0x00), so its hex reproduces the exact CRC'd image and boots.
if [[ "${VEHICLE}" == "AP_Periph" ]]; then
    OBJCOPY="${OBJCOPY:-arm-none-eabi-objcopy}"
    objcopy_path() {
        # Cygwin does not translate argv for native Windows ARM objcopy.
        case "$(uname -s)" in
            CYGWIN*) cygpath -am -- "$1" ;;
            *) printf '%s\n' "$1" ;;
        esac
    }
    APP_ELF="${BIN_DIR}/AP_Periph"
    APP_BIN="${RELEASE_DIR}/${OUT_BASE}.bin"
    BL_BIN="${RELEASE_DIR}/${BOARD_NAME}_bl.bin"
    if command -v "${OBJCOPY}" >/dev/null 2>&1 && [[ -f "${APP_BIN}" && -f "${BL_BIN}" ]]; then
        # App load address (e.g. 0x08010000) from the ELF's first ihex record; the
        # bootloader always loads at 0x08000000. Write to a temp file rather than
        # piping objcopy to /dev/stdout|sed -- in a redirected/background context
        # that pipe can leave objcopy blocked (zombie), stalling packaging.
        APP_HEX_TMP="$(mktemp)"
        "${OBJCOPY}" -O ihex "$(objcopy_path "${APP_ELF}")" "$(objcopy_path "${APP_HEX_TMP}")" 2>/dev/null || true
        APP_BASE="$(sed -n '1{s/^:02000004\([0-9A-Fa-f]\{4\}\).*/0x\10000/p;q}' "${APP_HEX_TMP}")"
        rm -f "${APP_HEX_TMP}"
        APP_BASE="${APP_BASE:-0x08010000}"
        "${OBJCOPY}" -I binary -O ihex --change-addresses "${APP_BASE}" "$(objcopy_path "${APP_BIN}")" "$(objcopy_path "${RELEASE_DIR}/${OUT_BASE}.hex")"
        "${OBJCOPY}" -I binary -O ihex --change-addresses 0x08000000 "$(objcopy_path "${BL_BIN}")" "$(objcopy_path "${RELEASE_DIR}/${BOARD_NAME}_bl.hex")"
        # Prefer waf's combined image. Merge a fallback structurally: plain
        # concatenation duplicates objcopy's start-address records on Windows.
        # intelhex is a required dependency of the Windows build environment.
        if [[ ! -f "${RELEASE_DIR}/${OUT_BASE}_with_bl.hex" ]]; then
            python3 - "${RELEASE_DIR}/${BOARD_NAME}_bl.hex" "${RELEASE_DIR}/${OUT_BASE}.hex" \
                "${RELEASE_DIR}/${OUT_BASE}_with_bl.hex" <<'PY'
import sys
from intelhex import IntelHex
boot = IntelHex(sys.argv[1])
app = IntelHex(sys.argv[2])
boot.start_addr = None  # retain only the application's start-address record
boot.merge(app, overlap="error")
boot.write_hex_file(sys.argv[3])
PY
        fi
    else
        echo "warning: ${OBJCOPY} or .bin missing; skipping AP_Periph hex generation" >&2
    fi
fi

# One manifest PER VEHICLE. A board that ships several vehicles off one board_id
# (AF-H7E: 6202 = Copter + Plane) writes into the same release dir, so a single
# manifest.txt was last-writer-wins: it claimed "vehicle=plane" while listing the
# arducopter files sitting next to it. Each vehicle now owns its own manifest and
# lists only its own artifacts; release.sh reads whichever ones are present.
MANIFEST_PATH="${RELEASE_DIR}/manifest_${OUT_BASE}.txt"   # release.sh looks for manifest_<apj basename>.txt
{
    echo "board=${BOARD_NAME}"
    echo "vehicle=${VEHICLE}"
    echo "vehicle_bin=${VEHICLE_BIN}"
    echo "out_base=${OUT_BASE}"
    if [[ -n "${VEHICLE_LABEL:-}" ]]; then echo "vehicle_label=${VEHICLE_LABEL}"; fi
    echo "source_tree=${AP_ROOT}"
    echo "board_config=${BOARD_DIR}/ardupilot"
    echo "ap_commit=$(git -C "${AP_ROOT}" rev-parse --short HEAD 2>/dev/null || echo unknown)"
    if [[ -n "${NOVAX_VERSION:-}" ]]; then echo "novax_version=${NOVAX_VERSION}"; fi
    echo "generated_at=$(date -Iseconds)"
    echo "files:"
    find "${RELEASE_DIR}" -maxdepth 1 -type f \
         \( -name "${OUT_BASE}.*" -o -name "${OUT_BASE}_*" \
            -o -name "${BOARD_NAME}_bl.*" \) -printf '  %f\n' | sort
} > "${MANIFEST_PATH}"

# The shared manifest.txt becomes a lie as soon as a second vehicle lands; drop it.
rm -f "${RELEASE_DIR}/manifest.txt"

echo "Packaged firmware in ${RELEASE_DIR}"
