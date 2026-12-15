# Patches not ported to ArduPilot 4.7.3 yet

These two novaX patches apply to the 4.6.3 branch (`novax-workspace`) only.
`AP_GPS_UBLOX` changed in 4.7, so `git apply` fails on both, and
`apply_patches.sh` only applies `patches/*.patch`.

| Patch | Used by | Why AF-H7E does not need it |
|---|---|---|
| 0003-novax-m10-lna-mode | F4 boards that define `AP_GPS_UBLOX_M10_LNA_MODE` | AF-H7E does not define it (default -1 = code compiled out) |
| 0005-novax-x20d-hdg2 | Boards that define `AP_GPS_UBLOX_X20_ENABLED` | AF-H7E does not define it (default 0 = code compiled out) |

Port a patch to 4.7 and move it back to `patches/` before moving a board
that defines one of these to this branch.
