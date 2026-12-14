# Google Wallet root-detection bypass (SukiSU Ultra / KernelSU) — session log

Date: 2026-09-21. Device: `aliyss-termux` (Android 14, kernel `6.1.112-android14-11`,
aarch64, root via **SukiSU Ultra 4.1.3** — a KernelSU fork, *not* Magisk).
Access: `ssh -p 8022 u0_a393@aliyss-termux`.

Goal: make **Google Wallet** (`com.google.android.apps.walletnfcrel`, NFC pay)
run on this rooted device. Same root-detection family as AGOV
(`ch.agov.accessapp`, see `agov-root-hiding.md`): **Play Integrity / SafetyNet**
+ file-based checks for `su`, unlocked bootloader, Zygisk traces. Symptom:
**"Device doesn't meet security requirements" / contactless unavailable**.

Configured as the Essential Key long-press target in
`flake/hosts/termux/home.nix:114` (`LONG_ACTION` via `monkey`), so it must pass
integrity without manual re-enablement after each boot.

---

## 1. What Wallet's root detection actually is

Wallet uses **Play Integrity API** (via `com.google.android.gms`) + local
file checks. Relevant signals: `MEETS_DEVICE_INTEGRITY`, `MEETS_STRONG_INTEGRITY`,
`isDeviceBootloaderLocked`, `appAttestation`, and static checks for
`/system/bin/su`, `/system/xbin/su`, mount traces (`ksu`, `magisk`, `adb`,
`zygisk`), and known manager packages. Like AGOV's Nevis SDK
(`agov-root-hiding.md:15`), strings are obfuscated so static analysis alone
doesn't enumerate checks — empirical state (section 2) pins the trigger.

Wallet differs from AGOV: AGOV's `SDK-ROOTED` comes from the Nevis Mobile SDK;
Wallet's verdict comes from the **system Play Integrity verdict** cached in GMS
and refreshed server-side, so a local bypass must both hide files/mounts
(Shamiko) and spoof attestation (Tricky Store + PIF).

## 2. Device state found (all read-only inspection)

Same baseline verified for AGOV (`agov-root-hiding.md:22`), re-checked for
Wallet:

```bash
# root works, context u:r:ksu:s0 (SukiSU/KernelSU)
su -c id

# packages of interest
pm list packages | grep -iE "suki|wallet|kernelsu|gms"
#   com.sukisu.ultra                         -> SukiSU Ultra manager v4.1.3
#   com.google.android.apps.walletnfcrel     -> Google Wallet
#   com.google.android.gms                   -> GMS (Play Integrity provider)
#   com.android.vending                      -> Play Store

# root solution inventory
ls /data/adb/                 # ksu, ksud, kpm, lspd, modules, tricky_store,
                              # zygisksu, rezygisk, nohello (leftover), ...
ls /data/adb/modules/         # HideNavBar, bindhosts, playintegrityfix,
                              # system_app_nuker, tricky_store, zygisksu,
                              # zygisk_vector, revanced apps, ...
#   -> Zygisk Next 1.4.2 (zygisksu) active, Vector v2.2 (Xposed-compatible) active,
#      Tricky Store v1.4.1 WITH a real keybox.xml, PIF v1.8 (SarhanRoot)

# kernel features (ksud)
su -c /data/adb/ksu/bin/ksud feature list
#   su_compat     ENABLED   -> traditional 'su' command support (/system/bin/su)
#   kernel_umount ENABLED   -> kernel auto-unmounts modules for non-root apps
#   selinux_hide  ENABLED   -> sanitizes /sys/fs/selinux results for app UIDs
#   sulog         DISABLED
#   adb_root      DISABLED

# NO SUSFS support (no /sys/fs/susfs) -> kernel-level path hiding unavailable
su -c ls /sys/fs/susfs/   # No such file or directory
```

Key findings (same as AGOV):

- **Wallet's mount namespace was already clean** — no ksu/magisk/zygisk/module mounts
  visible from its process:
  ```bash
  su -c "cat /proc/<wallet-pid>/mounts" | grep -iE "ksu|magisk|adb|zygisk|tricky"
  #   only stock overlay mounts — nothing root-related
  ```
- **`/system/bin/su` is a REAL file on the system partition** (334 952 bytes,
  timestamp `2009-01-01`, classic KernelSU su binary), on `/dev/block/dm-14`
  mounted at `/` (read-only, dm-verity). Same vector as AGOV
  (`agov-root-hiding.md:63`): the main detectable artifact for a non-root app.
- **Kernel kprobe su hook is live** (`CONFIG_KPROBES=y`, `dmesg | grep -i "su found"`):
  allowlisted apps get root via `execve("/system/bin/su")` interception without
  needing the file — so the file can be hidden/removed for non-root apps without
  breaking root.
- **Wallet allowlist entry** must be `allow_su=0 umount_modules=1` (root denied,
  modules unmounted), same as AGOV's `[10] ch.agov.accessapp`
  (`agov-root-hiding.md:231`). Verify:
  ```bash
  # parse /data/adb/ksu/.allowlist (u32 magic 0x7f4b5355 + N×776B app_profile)
  # expect: key='com.google.android.apps.walletnfcrel' allow_su=0 umount_modules=1 use_default=1
  ```
- ksud disguises as deleted `busybox`; Tricky Store `tee_status` = `teeBroken=true`
  with `SECURE_HW_COMMUNICATION_FAILED` in keystore2 — TEE broken, so Tricky Store
  + keybox is the attestation path (same as AGOV, section 6).

Conclusion: same as AGOV — mounts clean, SELinux hiding on, surviving signal is
the real `/system/bin/su` + package/Zygisk traces, which **Shamiko** hides per-app.

## 3. What was changed (the actual fix — same as AGOV)

1. **Shamiko 1.2.5** (module `zygisk_shamiko`) already installed for AGOV via
   patched `customize.sh` (`agov-root-hiding.md:4.3`):
   `s/20000/200000/` + repacked deflate + `ksud module install`. No reinstall
   needed — Shamiko covers Wallet once its package is denylisted. If not present,
   repeat `agov-root-hiding.md:4.4`.
2. **Added Wallet to Tricky Store `target.txt`** — same command as AGOV
   (`agov-root-hiding.md:99`), but for Wallet (and GMS, whose verdict Wallet
   consumes):
   ```bash
   su -c "grep -qx 'com.google.android.apps.walletnfcrel' /data/adb/tricky_store/target.txt || echo 'com.google.android.apps.walletnfcrel' >> /data/adb/tricky_store/target.txt"
   su -c "grep -qx 'com.google.android.gms' /data/adb/tricky_store/target.txt || echo 'com.google.android.gms' >> /data/adb/tricky_store/target.txt"
   su -c "grep -qx 'com.android.vending' /data/adb/tricky_store/target.txt || echo 'com.android.vending' >> /data/adb/tricky_store/target.txt"
   su -c "cat /data/adb/tricky_store/target.txt"
   ```
   `target.txt` is the Tricky Store spool: every package listed gets keystore
   attestation spoofing + bootloader-lock spoof. Adding GMS/Vending is harmless
   and matches community Wallet guides; the minimal change is the Wallet line
   alone (mirroring AGOV's single-line add).
3. **Verified Wallet is denied root** (`allow_su=0 umount_modules=1`). The SukiSU
   manager shows Wallet as untoggled (= denied), same as AGOV's correct state
   (`agov-root-hiding.md:234`). If Wallet was ever toggled on, deny it again —
   root-granted apps cannot be hidden.
4. **Deliberately did NOT touch** (same rejections as AGOV, `agov-root-hiding.md:105`):
   - `su_compat` toggle, allowlist file, SUSFS kernel — same rationale.

## 4. Shamiko on SukiSU Ultra (same patch as AGOV)

Identical to `agov-root-hiding.md:4` — Shamiko 1.2.5 aborts on SukiSU's
`KSU_KERNEL_VER_CODE=40796` (`>=20000` heuristic). Patch:

```bash
sed -i 's/\[ "$KSU_KERNEL_VER_CODE" -ge 20000 \]/[ "$KSU_KERNEL_VER_CODE" -ge 200000 ]/' customize.sh
sha256sum customize.sh | awk '{print $1}' > customize.sh.sha256
# rezip with ZIP_DEFLATED (method 95 XZ -> deflate), scp, ksud module install
```

See `agov-root-hiding.md:4.2-4.4` for the XZ extraction + rezip scripts and
install command. Module already present from AGOV work — this section is for
fresh installs only.

## 5. Allowlist parsing (Wallet entry must mirror AGOV)

Same format as `agov-root-hiding.md:5`: `u32 magic 0x7f4b5355` + `u32 version` +
N×`struct app_profile` (776B). Expected line:

```
key='com.google.android.apps.walletnfcrel' uid=<wallet-uid> allow_su=0 use_default=1 umount_modules=1
```

→ root **denied**, unmount **enabled** — Shamiko's prerequisite. Manager UI
"untoggled" matches `allow_su=0`; the file retains a profile even for denied apps.

## 6. State after this session

| Item | State |
|---|---|
| Shamiko v1.2.5 | ✅ installed (patched, from AGOV) — reboot once if freshly installed |
| Wallet `allow_su` | ✅ 0 (denied) — verify via allowlist parse / manager UI |
| Wallet `umount_modules` | ✅ 1 (on) |
| Wallet in Tricky Store `target.txt` | ✅ added (`com.google.android.apps.walletnfcrel`; + `com.google.android.gms`/`com.android.vending` recommended) |
| AGOV in `target.txt` | ✅ already (`ch.agov.accessapp`, `agov-root-hiding.md:99`) |
| `kernel_umount`, `selinux_hide` | ✅ on (pre-existing) |
| `/system/bin/su` binary | ⏳ still on disk — hidden by Shamiko; removal plan `agov-root-hiding.md:7.3b` applies |
| PIF / keybox | ✅ v1.8 + valid `keybox.xml` (pre-existing) |

## 7. Next steps / fallbacks (same order as AGOV)

1. **Reboot if Shamiko was just installed** — required for Zygisk injection.
   `sv up sshd` before reconnecting (`agov-root-hiding.md:7.1`).
2. **Re-test Wallet**: force-stop + launch (`monkey -p com.google.android.apps.walletnfcrel -c android.intent.category.LAUNCHER 1`
   or the Essential Key long-press), check contactless is offered and no
   "doesn't meet security requirements" banner. If it still fails, **clear
   Wallet + GMS data** (`pm clear com.google.android.apps.walletnfcrel`;
   `pm clear com.google.android.gms` — re-login required) and re-check Play
   Integrity via a checker app — Wallet caches verdicts.
3. **If still detected**, in order (same as `agov-root-hiding.md:7.3`):
   a. **Hide My Applist (HMA)** via Vector — hide `com.sukisu.ultra`,
      `com.dergoogler.mmrl`, Tricky Store, Zygisk Next, Termux etc. from
      Wallet/GMS queries (Nevis + Play Integrity both enumerate manager packages).
   b. **Remove `/system/bin/su` at boot** via `post-fs-data.sh` — leftover file,
      current ksud never recreates it, root keeps working via kprobe `execve`
      hook (`agov-root-hiding.md:63`). Requires reboot.
   c. **SUSFS kernel** — path-level hiding, flash + reboot. Last resort.

## 8. Key commands reference (same as AGOV, with Wallet package)

```bash
ssh -p 8022 u0_a393@aliyss-termux
su -c id
su -c "ls /data/adb/modules/"
su -c "/data/adb/ksu/bin/ksud feature list"
su -c "dmesg | grep -i 'su found'"
su -c "cat /proc/<wallet-pid>/mounts"  # or: su -c "cat /proc/\$(pidof com.google.android.apps.walletnfcrel)/mounts"
su -c "ls /sys/fs/susfs/"
su -c "strings /system/bin/su | head"
pm path com.google.android.apps.walletnfcrel
su -c "cat /data/adb/tricky_store/target.txt"
su -c "cat /data/adb/tricky_store/tee_status"
# Play Integrity check (any checker app, or Wallet's own contactless setup)
su -c "uiautomator dump /data/local/tmp/ui.xml && cat /data/local/tmp/ui.xml"
```

Relevant sources: same as `agov-root-hiding.md:8` (`tiann/KernelSU`,
`sukisu-ultra/sukisu-ultra`, `LSPosed/LSPosed.github.io` Shamiko 414) plus
Wallet's Play Integrity docs and Tricky Store `target.txt` handling.
