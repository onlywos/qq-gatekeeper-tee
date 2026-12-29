> **Warning:** This repository contains personalized fixes and tuning made specifically for my own Oppo A12 and my own setup. It is not a general release. Using it on another device or setup may break things, including boot failures. Use at your own risk; no support or guarantee is provided.

# QQ Gatekeeper TEE Fix

Recovery-flashable fingerprint fix for the **Oppo A12** running a GSI
(tested on LineageOS 19.1 / Android 12L with the stock A71 vendor).

## Problem

Fingerprint enrollment fails on the GSI: touching the sensor produces no
enrollment response and the framework cancels with error 5. The root cause
is not in the GSI or the kernel, it is in the vendor partition:

1. `/vendor/lib64/hw/` is missing the 64-bit gatekeeper symlinks
   `gatekeeper.mt6765.so` and `gatekeeper.oppo6765_19451.so` pointing to
   `libMcGatekeeper.so` (they only exist in 32-bit `/vendor/lib/hw/`).
   Without them the gatekeeper service falls back to the software
   gatekeeper, and the Egis fingerprint HAL rejects the software-signed
   HardwareAuthToken.
2. `/data/vendor/mcRegistry/TbStorage` is missing, which the Trustonic
   (mobicore) daemon needs.

## What this does

Flashing the ZIP in a custom recovery (OrangeFox/TWRP) permanently creates
the two gatekeeper symlinks directly in the vendor partition and creates
the Trustonic folder in `/data`. No root module is needed afterwards, and
the fix survives GSI and kernel changes. It only needs to be flashed again
after flashing a stock vendor image, or after wiping data (for the
`/data` folder).

## Usage

1. Flash the GSI (and GApps) as usual.
2. Flash `QQ-GatekeeperTEE-Recovery.zip` in OrangeFox/TWRP.
3. Reboot to system. If the phone keeps returning to recovery, clear the
   MediaTek `para` boot flag:
   `dd if=/dev/zero of=/dev/block/by-name/para bs=32 count=1`
4. Set up the screen lock pattern/PIN, then enroll the fingerprint.

## Build

```sh
./build.sh
```

This produces `QQ-GatekeeperTEE-Recovery.zip` containing only the
`META-INF/` recovery installer.

## Notes

- Device-specific: Oppo A12 (mt6765 / oppo6765_19451, Egis ET520 sensor).
  Do not flash on other devices.
- This repository contains only the recovery installer script. It contains
  no proprietary Oppo/MediaTek binaries.
