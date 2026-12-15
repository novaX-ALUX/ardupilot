# Sourced by the canonical builder. Never fall back silently to system GCC.
AP_SDK="${NOVAX_AP_SDK_ROOT:-}"
case "$(uname -s)" in
    CYGWIN*|MINGW*|MSYS*)
        if [[ -n "$AP_SDK" ]]; then
            AP_SDK="$(cygpath -au "$AP_SDK")"
        else
            # Reuse one native Windows installation for all FC/GNSS products.
            for candidate in \
                "${LOCALAPPDATA:-}/novaX/toolchains/gcc-arm-none-eabi-10-2020-q4-major" \
                'C:/Program Files (x86)/GNU Arm Embedded Toolchain/10 2020-q4-major' \
                'C:/Program Files (x86)/GNU Arm Embedded Toolchain/10 2020-q4-major-win32'; do
                candidate="$(cygpath -au "$candidate")"
                if [[ -x "$candidate/bin/arm-none-eabi-gcc.exe" ]] && \
                   [[ "$("$candidate/bin/arm-none-eabi-gcc.exe" -dumpfullversion | tr -d '\r')" == 10.2.1 ]]; then
                    AP_SDK="$candidate"
                    break
                fi
            done
        fi
        ;;
    *)
        # Retained for existing remote CI; local novaX builds use the Windows entry point.
        AP_SDK="${AP_SDK:-${XDG_CACHE_HOME:-$HOME/.cache}/novax/toolchains/gcc-arm-none-eabi-10-2020-q4-major}"
        ;;
esac
if [[ ! -x "$AP_SDK/bin/arm-none-eabi-gcc" ]]; then
    echo 'ARM GCC 10.2.1 not found. Check the Windows installation or run Tools/novax/install_toolchain.sh.' >&2
    echo 'Or set NOVAX_AP_SDK_ROOT to an existing GCC 10.2.1 toolchain.' >&2
    exit 1
fi
[[ "$("$AP_SDK/bin/arm-none-eabi-gcc" -dumpfullversion | tr -d '\r')" == 10.2.1 ]] || {
    echo 'ArduPilot requires the upstream GCC 10.2.1 toolchain' >&2; exit 1;
}
export PATH="$AP_SDK/bin:$PATH"
