> **Warning:** This repository contains personalized fixes made specifically for my own Oppo A12 and my own setup. It is not a general release. Using it on another device or setup may break things, including boot failures and lockscreen lockout. Use at your own risk; no support or guarantee is provided.

# QQ Gatekeeper TEE

Fingerprint enrollment/unlock fix ("TEE" in the name is the Trusted Execution Environment, the secure hardware area that verifies the lockscreen) for the **Oppo A12** (3/32 GB, MediaTek
mt6765) running a GSI (Generic System Image — a generic Android system image) on top of the stock vendor partition.

It comes in two forms that do the same core job two different ways:

1. **Recovery ZIP (recommended)** — flashed once in a custom recovery; writes
   the fix permanently into the vendor partition. No root module needed
   afterwards.
2. **Root module v1.3** — a Magisk / KernelSU module that overlays the same
   fix at every boot, only while the module is enabled.

Phone-confirmed working (enroll + unlock) on 2026-12-24.

## The problem

On a GSI, fingerprint enrollment fails: touching the sensor during enrollment
produces no response and the framework cancels enrollment with **error 5**
(`FINGERPRINT_ERROR_CANCELED`). The sensor itself, the fingerprint HAL, and
the kernel are all fine — the bug is in the stock vendor partition, in two
places:

### Root cause 1: missing 64-bit gatekeeper symlinks

Android's gatekeeper service loads its hardware implementation by name from
the vendor partition: `gatekeeper.<platform>.so` in `/vendor/lib64/hw/` for a
64-bit service. On this device the real implementation is the Trustonic TEE
gatekeeper, `libMcGatekeeper.so`, and the two names the service looks for are:

- `gatekeeper.mt6765.so`
- `gatekeeper.oppo6765_19451.so`

In the stock A71 vendor these exist only as symlinks in the **32-bit**
directory `/vendor/lib/hw/`. The 64-bit directory `/vendor/lib64/hw/` has
`libMcGatekeeper.so` but **not** the two `gatekeeper.*.so` symlinks pointing
to it.

So the 64-bit gatekeeper service finds no hardware implementation and silently
falls back to the **software gatekeeper**. That is fatal for fingerprint
enrollment: when you enroll, gatekeeper issues a `HardwareAuthToken` (HAT)
that the fingerprint HAL must verify before it accepts a new template. The
Egis ET520 fingerprint HAL checks that token in the TEE and rejects a
software-signed one (`rbs_chk_auth_token` fails). Enrollment therefore never
progresses and the framework cancels it with error 5.

### Root cause 2: missing Trustonic storage folder

The Trustonic (mobicore) TEE daemon needs its storage folder,
`/data/vendor/mcRegistry/TbStorage`, to store keys. On stock firmware an init
trigger creates it; on this GSI that trigger never fires (data is unencrypted,
`ro.crypto.state=unsupported`), so the folder simply does not exist and the
TEE side cannot store anything.

Both have to be fixed: the symlinks so gatekeeper talks to the TEE at all,
and the folder so the TEE daemon can persist its data.

## Tested on / not supported

| | |
|---|---|
| Device | Oppo A12, 3/32 GB, mt6765 (`oppo6765_19451`), Egis ET520 fingerprint sensor |
| ROM | LineageOS 19.1 GSI (Android 12L) |
| Vendor | Stock Oppo A71 vendor partition |
| Data | Unencrypted |
| Confirmed | Fingerprint enroll + unlock, 2026-12-24 |

**Not supported / untested:** any other device (including other mt6765
phones — the symlink names are device-specific), other vendor versions,
stock ColorOS (fingerprint already works there; do not flash this), encrypted
data setups, and other GSIs/Android versions. They might work, but they have
not been tested.

## Downloads

Release **v1.3** (2026-12-31):
<https://github.com/onlywos/qq-gatekeeper-tee/releases/tag/v1.3>

| File | Size | MD5 | What it is |
|---|---:|---|---|
| `QQ-GatekeeperTEE-Recovery.zip` | 1629 bytes | `c5248f84cc4f5ef5ab3d4c96a80225f1` | Recovery-flashable permanent fix (**recommended**) |
| `QQ-GatekeeperTEE-v1.3.zip` | 3111 bytes | `84cbc142f935d107eff23b3dfa8fc6d1` | Magisk / KernelSU module (versionCode 4) |

### Which one should you pick?

| | Recovery ZIP | Module v1.3 |
|---|---|---|
| How it applies the fix | Writes symlinks directly into the vendor partition | Overlays symlinks at boot via the root manager's mount system |
| Needs root | No | Yes (Magisk, or KernelSU/APatch + metamodule) |
| Needs custom recovery | Yes (TWRP/OrangeFox) | No |
| Survives GSI/kernel changes | Yes | Yes, as long as root + module stay installed |
| Survives stock vendor reflash | **No** — reflash the ZIP | Yes (overlay is re-applied at boot) |
| Survives data wipe | Symlinks yes; `TbStorage` folder no — reflash the ZIP | No (module lives in `/data`) |
| Risk if removed/disabled later | None — fix is in vendor, nothing to remove | **Lockout risk** — see Safety below |
| Extra features | None | Recreates `TbStorage` every boot; cleans orphan fingerprint templates |

**Pick the recovery ZIP** unless you have a specific reason not to. It is the
permanent fix: flash once, forget it, no module to accidentally disable. The
module exists as the no-recovery alternative and as a helper that recreates
the Trustonic folder after a data wipe.

## How it works

### Recovery ZIP

The ZIP contains only a recovery installer
(`META-INF/com/google/android/update-binary`, a shell script; the
`updater-script` is a one-line comment). When flashed it:

1. Mounts `/vendor` and `/data`.
2. Aborts if `/vendor/lib64/hw` does not exist.
3. Creates the two symlinks permanently in the vendor partition:
   - `/vendor/lib64/hw/gatekeeper.mt6765.so` → `libMcGatekeeper.so`
   - `/vendor/lib64/hw/gatekeeper.oppo6765_19451.so` → `libMcGatekeeper.so`
4. Creates `/data/vendor/mcRegistry/TbStorage`, owned by `1000:1000`
   (system), mode `700` on both directories.
5. Prints the `para` flag rescue command (see Rescue) in case the phone
   keeps rebooting into recovery.

That's all. No binaries are installed; the symlinks point at the
`libMcGatekeeper.so` that is already in your vendor partition.

### Module v1.3

Module ID `qq_gk_tee`. Contents:

| File | Purpose |
|---|---|
| `module.prop` | Name/version metadata (v1.3, versionCode 4) |
| `system/vendor/lib64/hw/gatekeeper.mt6765.so` | Symlink → `libMcGatekeeper.so`, overlaid onto `/vendor/lib64/hw/` at boot |
| `system/vendor/lib64/hw/gatekeeper.oppo6765_19451.so` | Symlink → `libMcGatekeeper.so`, overlaid onto `/vendor/lib64/hw/` at boot |
| `customize.sh` | Install-time check: aborts if `/vendor/lib64/hw/libMcGatekeeper.so` is missing; warns to remove PIN/pattern before rebooting |
| `post-fs-data.sh` | Runs at the post-fs-data boot stage: recreates `/data/vendor/mcRegistry/TbStorage` (owner `system:system`, mode `700`, SELinux labels restored with `restorecon`), then runs the template cleanup |
| `cleanup.sh` | Deletes orphan fingerprint templates (see below) |
| `action.sh` | The module's Action button in the manager app: runs the cleanup on demand and lists `/data/vendor_de/0/fpdata/` |

**Orphan template cleanup:** failed enrollment attempts leave template files
(`tp_<id>` / `bk_tp_<id>`) in `/data/vendor_de/0/fpdata/` that no longer
correspond to an enrolled finger. `cleanup.sh` reads the active finger IDs
from `/data/system/users/0/settings_fingerprint.xml` (Android Binary XML:
the `fingerId` attribute values, big-endian int32) and deletes every
`tp_*`/`bk_tp_*` pair whose ID is not in that active set. It runs at every
boot (from `post-fs-data.sh`) and on demand via the Action button. Templates
belonging to currently enrolled fingers are never touched.

Note the overlay only exists **while the module is enabled**. Disable or
remove the module and the symlinks disappear on the next reboot — see the
lockout warning under Safety.

## What it changes / does not touch

Changes (recovery ZIP):

- Adds two symlinks in `/vendor/lib64/hw/`.
- Creates `/data/vendor/mcRegistry/TbStorage` (owner `1000:1000`, mode `700`).

Changes (module):

- Overlays the same two symlinks at boot (vendor partition itself untouched).
- Recreates `/data/vendor/mcRegistry/TbStorage` at every boot (owner
  `system:system`, mode `700`, `restorecon` applied).
- Deletes orphan fingerprint template files in `/data/vendor_de/0/fpdata/`.

Does **not** touch, in either form: the kernel, boot/dtbo/vbmeta, the GSI
system image, any existing vendor file (the symlinks are new names; nothing
is overwritten except a previous copy of the same symlink), your lockscreen
credential, enrolled fingerprint templates that are still registered, or any
proprietary binary — this repo and both ZIPs contain only shell scripts and
symlinks, no Oppo/MediaTek/Trustonic binaries.

## Requirements and safety

> **⚠ Lockout warning — read this first.**
> Gatekeeper is what verifies your PIN/pattern. Switching gatekeeper
> implementations (software → TEE, or TEE → software) while a lockscreen
> credential exists can make that credential unverifiable and lock you out.
> **Remove your PIN/pattern/password before rebooting** whenever you change
> which gatekeeper is active: before the first reboot after flashing the
> recovery ZIP or installing the module, and — critically — before disabling
> or removing the module if you enrolled a fingerprint while it was active.
> After rebooting, set a fresh PIN/pattern first, then enroll the
> fingerprint. This is exactly why the permanent recovery ZIP is recommended:
> once it is in the vendor partition there is no module whose removal can
> silently switch gatekeeper back to software.

Requirements:

- Oppo A12 with the stock A71 vendor (see Tested on).
- Recovery ZIP path: a custom recovery that can mount `/vendor` and `/data`
  (TWRP/OrangeFox). No root needed.
- Module path: Magisk, **or** KernelSU/APatch **with a metamodule** (such as
  NoMount) installed — plain KernelSU/APatch cannot mount the
  `system/vendor/...` overlay by itself, so without a metamodule the symlinks
  will not appear and the module will appear to do nothing.
- Backups: keep a copy of your current boot image and know how to get back
  into recovery. If you use the module path, also keep the module ZIP on the
  phone so you can reinstall it from recovery if needed. Backing up the
  `para` partition before flashing is a good idea (see Rescue).

## Installation

### Option A: recovery ZIP (recommended)

1. Download `QQ-GatekeeperTEE-Recovery.zip` from the
   [v1.3 release](https://github.com/onlywos/qq-gatekeeper-tee/releases/tag/v1.3)
   and check its MD5 (table above).
2. If a PIN/pattern/password is set, **remove it** (Settings → Security →
   Screen lock → None) before continuing.
3. Reboot to custom recovery (TWRP/OrangeFox).
4. Flash `QQ-GatekeeperTEE-Recovery.zip`. It should print
   `Selesai. Reboot system.` ("Done. Reboot system." — installer messages are
   in Indonesian).
5. Reboot to system. If the phone keeps coming back to recovery, see Rescue
   (`para` flag) below — this is a known MediaTek quirk, not a failed flash.
6. Set up a fresh PIN/pattern, then enroll your fingerprint
   (Settings → Security → Fingerprint).

You only need to flash it again after flashing a stock vendor image (which
overwrites the symlinks) or after wiping data (which removes `TbStorage`).
GSI and kernel changes do not affect it.

### Option B: module v1.3

1. Download `QQ-GatekeeperTEE-v1.3.zip` from the
   [v1.3 release](https://github.com/onlywos/qq-gatekeeper-tee/releases/tag/v1.3)
   and check its MD5 (table above).
2. On KernelSU/APatch, make sure a metamodule (e.g. NoMount) is installed and
   active first. On Magisk, nothing extra is needed.
3. If a PIN/pattern/password is set, **remove it** before rebooting.
4. Install the ZIP from your root manager app (Magisk / KernelSU / APatch →
   Modules → Install from storage). The installer aborts if
   `libMcGatekeeper.so` is not found in `/vendor/lib64/hw/` — that means your
   vendor is not the expected one; do not force it.
5. Reboot.
6. Set up a fresh PIN/pattern, then enroll your fingerprint.

Keep the module enabled for as long as you use that fingerprint enrollment.
See Uninstall before ever disabling/removing it.

## Verify it worked

1. **Enrollment completes** and fingerprint unlock works from the lockscreen.
   That is the real test.
2. The symlinks exist (root shell or `adb shell su -c`):

   ```sh
   ls -la /vendor/lib64/hw/gatekeeper*
   ```

   Expected output includes both entries as symlinks:

   ```text
   gatekeeper.mt6765.so -> libMcGatekeeper.so
   gatekeeper.oppo6765_19451.so -> libMcGatekeeper.so
   ```

   (With the module, this is only true while the module is enabled; with the
   recovery ZIP it is always true until the vendor is reflashed.)
3. The Trustonic folder exists:

   ```sh
   ls -ld /data/vendor/mcRegistry /data/vendor/mcRegistry/TbStorage
   ```

   Both should exist, owned by system, mode `drwx------`.

## Uninstall / rollback / rescue

### Recovery ZIP

There is nothing to uninstall in normal use — the fix is two symlinks in
vendor plus a folder in `/data`. To fully revert: remove the PIN/pattern and
delete enrolled fingerprints first, then either delete the two symlinks from
`/vendor/lib64/hw/` in recovery, or reflash the stock vendor image (which
removes them anyway). Deleting `/data/vendor/mcRegistry` is optional; leaving
it is harmless.

### Module

1. **Remove the PIN/pattern and delete enrolled fingerprints first.** If you
   skip this and reboot with the module disabled/removed, gatekeeper falls
   back to software and your existing credential may no longer verify —
   lockout.
2. Disable or remove `QQ Gatekeeper TEE` in your root manager and reboot.
3. Optionally flash the recovery ZIP instead, so the fix becomes permanent
   (recommended), then set a fresh PIN/pattern and re-enroll.

### Rescue: phone keeps rebooting into recovery (`para` flag)

This device has no `misc` partition. A leftover `boot-recovery` flag at
offset 0 of the MediaTek `para` partition (left by `reboot recovery` and not
cleared by some recoveries) sends **every** boot back to recovery, which can
make a perfectly good flash look broken. If that happens, run this in the
recovery terminal to clear the first 32 bytes of `para`:

```sh
dd if=/dev/zero of=/dev/block/by-name/para bs=32 count=1
```

Then reboot to system. (Back up `para` first if you want a copy:
`dd if=/dev/block/by-name/para of=/sdcard/para-backup.img`.)

## Build from source

The recovery ZIP builds from this repository:

```sh
./build.sh
```

This produces `QQ-GatekeeperTEE-Recovery.zip` containing only the `META-INF/`
recovery installer (requires `zip`).

Honest note on sources: **this repository currently contains only the
recovery installer source** (`META-INF/`, `build.sh`, this README). The
module's source is the v1.3 release ZIP itself — it is plain shell scripts
plus two symlinks, so unzipping `QQ-GatekeeperTEE-v1.3.zip` gives you the
complete, readable module; repackaging it is just zipping those files back up
with the symlinks preserved (`zip -ry`). The module source is not in this
repo's tree yet.

## Known limitations

- Device/vendor-specific by design: symlink names, sensor, and TEE are all
  Oppo A12 / A71-vendor specific. Other devices need their own names.
- Only tested on LineageOS 19.1 GSI + A71 vendor, unencrypted data. Other
  GSIs, Android versions, vendor versions, and encrypted-data setups are
  untested.
- The recovery installer checks that `/vendor/lib64/hw` exists, but does not
  verify `libMcGatekeeper.so` is present (the module installer does). On the
  expected vendor it always is; on a wrong vendor the symlinks would dangle.
- Installer/module messages are partly in Indonesian.
- The module's orphan-template cleanup assumes user 0 and the
  `settings_fingerprint.xml` ABX layout of this setup; it silently does
  nothing if the files it expects are absent.
- No support, no guarantee (see warning at the top).

## Credits

- Made by QQ for my own Oppo A12; fingerprint fix phone-confirmed 2026-12-24.
- The gatekeeper implementation itself (`libMcGatekeeper.so`) is the stock
  Trustonic TEE library already present in the vendor partition — this
  project only adds the missing symlinks and folder so Android can find and
  use it. No proprietary Oppo/MediaTek/Trustonic binaries are included or
  redistributed.

No license file is included in this repository.

## Related repositories

Other personalized Oppo A12 projects of mine:

- [onlywos/qq-kernel-oppo-a12](https://github.com/onlywos/qq-kernel-oppo-a12) — custom kernel
- [onlywos/qq-recovery-oppo-a12](https://github.com/onlywos/qq-recovery-oppo-a12) — custom TWRP recovery
- [onlywos/qq-connsys-ready](https://github.com/onlywos/qq-connsys-ready) — module that signals the MediaTek connectivity driver as ready so Wi-Fi starts automatically
- [onlywos/qq-tuning](https://github.com/onlywos/qq-tuning) — boot-time module (named "QQ Tuning") applying memory (compressed swap), CPU scheduler, storage and charging settings
