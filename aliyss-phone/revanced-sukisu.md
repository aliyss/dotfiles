# ReVanced + SukiSU Ultra (2026-09-21)

## Summary

Manual `ReVanced Manager` (`app.revanced.manager.flutter:200700011`) sideload (`com.google.android.youtube:1557278144` via `com.google.android.apps.nbu.files`) required reflash on every reboot/update. Fixed by using `j-hc/revanced-magisk-module` per-app magisk modules bound via `SukiSU Ultra` (`com.sukisu.ultra`, `KernelSU`, `u:r:ksu:s0`, `CapEff:0` in Nix sandbox). YouTube now auto-mounts, no Manager needed.

## Current modules (`/data/adb/modules:1`)

```
bindhosts, HideNavBar, open_fonts, playintegrityfix, tricky_store, trustusercerts, zygisk_shamiko, zygisksu:1.5.0, zygisk_vector
com.google.android.apps.photos-revanced:7.69.0.888996316 (stock 7.92.0.980155911 -> mismatch, outdated)
com.google.android.youtube-revanced:20.40.45 (stock 20.40.45 -> fixed, mount_success)
com.instagram.android-revanced:425.0.0.0.56 (stock 444.0.0.43.85 -> outdated)
ml.docilealligator.infinityforreddit.plus-revanced:8.2.5 (not installed)
zygisk-detach:v1.24.0 (installed 2026-09-21, detaches youtube + music)
```

`j-hc` builds one module per `packageName` (`module.prop:1` `id=com.google.android.youtube-ReVanced`). In `SukiSU -> Modules` they appear as `YouTube ReVanced` etc., not single `revanced-magisk-module`.

## Root in Nix sandbox

Termux+Nix runs in `herdr` chroot (`ROOTFS=~/.nix/rootfs`, `mnt:[4026534810]` vs `runsvdir mnt:[4026534797]`, `hidepid=invisible`, `SUSFS`). Host `/data/adb`, `/system/bin/su` hidden. Normal `su`/`tsu`/`sudo` wrapper (`/data/data/com.termux/files/usr/bin/su:1` loops `/debug_ramdisk/su` etc.) -> `No su program found`.

SukiSU `ksud` intercepts `faccessat su->ksud` (`dmesg:1` `ksu fd installed:4`) but Termux wrapper doesn't implement `ksud` protocol. Real root via `ksud` CLI:

```
/system/bin/linker64 ~/sukisu-mgr/lib/arm64-v8a/libksud.so debug su -g   # global mount ns
```

`debug su` has no `-c`; pipe commands: `printf 'id\n' | ... debug su -g`.

Fix installed as fish functions:

* `~/.config/fish/functions/su.fish:1` - handles `su`, `su -c 'cmd'`, `su -g -c`
* `~/.config/fish/functions/sudo.fish:1`, `tsu.fish:1` - same

Now `fish -c 'su -c "id; /system/bin/mount | grep youtube"'` -> `uid=0` + bind mount.

## Bug fixed: `service.sh` version check

`/data/adb/modules/*-revanced/service.sh:12`

```sh
stock_version="$(dumpsys package "$package_name" | grep versionName | cut -d "=" -f2)"
```

`dumpsys package com.google.android.youtube` outputs two `versionName` (`20.40.45` + `20.02.40`) -> `stock_version="20.40.45\n20.02.40"` != `"20.40.45"` -> `Not mounting as versions don't match` (`log:1`).

Patched all 4 revanced `service.sh`:

```sh
stock_path="$(/system/bin/pm path ...)"  # full path
stock_version="$(/system/bin/dumpsys package "$package_name" | grep versionName | head -n1 | cut -d "=" -f2 | tr -d " ")"
```

Manual mount verified:

```
/system/bin/chcon u:object_r:apk_data_file:s0 /data/adb/modules/com.google.android.youtube-revanced/com.google.android.youtube.apk
/system/bin/mount -o bind $base_path $stock_path -> /dev/block/dm-58 on .../base.apk type f2fs (rw,...)
```

`173M` (`181157680` bytes) now mounted over `162M` stock. Log now `base_version:20.40.45 stock_version:20.40.45`.

Other modules still outdated (photos `7.69` vs `7.92`, instagram `425` vs `444`) - update via `https://github.com/j-hc/revanced-magisk-module/releases` (`20221095` latest is `morphe` `21.16.256`) or downgrade stock.

### Autostart survives module reinstalls

The manual `service.sh` patch regressed when the YouTube module was reinstalled
(2026-12-04 APK): the stock script came back with the two-`versionName` bug, so
nothing mounted at boot. Two layers now keep YouTube patched on every boot:

1. The module's `service.sh` is patched again (`head -n1 | tr -d " "`, and
   `mount` addressed as `/system/bin/mount`), so the module's normal
   boot-time mount works.
2. A boot hook independent of the module:
   `aliyss-phone/scripts/revanced-youtube.sh`, installed on the phone at
   `/data/adb/service.d/revanced-youtube.sh` (SukiSU runs `service.d` scripts at
   late_start). It waits for `sys.boot_completed` + 20s (after the module's
   attempt), resolves `pm path`, skips if already mounted, then `chcon` +
   `mount -o bind` the module APK. A module reinstall can overwrite
   `service.sh` again without breaking autostart.

Install or refresh the hook (after editing the repo copy):

```sh
su -c 'cp /data/data/com.termux/files/home/.config/aliyss-phone/scripts/revanced-youtube.sh /data/adb/service.d/revanced-youtube.sh && chmod 755 /data/adb/service.d/revanced-youtube.sh'
```

It logs to `/data/adb/revanced-youtube.log` (`already mounted` on healthy boots,
`mounted ...` when it had to take over). Verified by running it manually: the
stock `base.apk` then reports the module APK's 181 MB size. (Not yet verified
across a real reboot.)

## zygisk-detach

`https://github.com/j-hc/zygisk-detach:v1.24.0:1` detaches `com.google.android.youtube` + `music` from Play Store to prevent version mismatch.

Install:

```
curl -L -o /data/data/com.termux/files/usr/tmp/zygisk-detach.zip https://github.com/j-hc/zygisk-detach/releases/download/v1.24.0/zygisk-detach-v1.24.0.zip
printf '... ksud module install ...' | ksud debug su -g
```

Fix web UI: zip only has `bin/arm64/detach`, but `webroot/ksu-webui.10ccb9b5.js:1` calls `/data/adb/modules/zygisk-detach/detach list` -> `webui.log:1` `inaccessible or not found`. Created wrapper:

`/data/data/com.termux/files/usr/tmp/detach:1` -> `/data/adb/modules/zygisk-detach/detach:1` (dispatch by `getprop ro.product.cpu.abi` to `bin/arm64/detach`).

```sh
su -c "/data/adb/modules/zygisk-detach/detach detach com.google.android.youtube com.google.android.apps.youtube.music"
su -c "/data/adb/modules/zygisk-detach/detach list" -> both detached, Changes are applied
rm /data/adb/modules/zygisk-detach/webui.log
```

Web UI `SukiSU -> Modules -> zygisk-detach -> Web UI` now loads.

## Verification

```sh
su -c "id; /system/bin/mount | grep youtube; cat /data/adb/modules/com.google.android.youtube-revanced/log"
su -c "cat /data/adb/revanced-youtube.log"   # boot hook (already mounted / mounted)
su -c "ls -l /data/adb/modules | grep revanced; grep -E '^id=|^name=' /data/adb/modules/*revanced/module.prop"
su -c "/data/adb/modules/zygisk-detach/detach list"
```

## ReVanced Manager

No longer needed for YouTube (module handles `odex` recompile, stock version install, mount). Keep only for building non-root `app.revanced.android.youtube` APKs or custom `config.toml` (`https://j-hc.github.io/rvmm-config-gen/`). Uninstall after migration if desired.

If Play Store still updates, ensure `zygisk-detach` detached and `Zygisk Next` enabled. For `Suspicious mount`/`Reflash needed` after reboot, consider `https://github.com/j-hc/rvmm-zygisk-mount`.
