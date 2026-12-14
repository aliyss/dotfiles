# UBS Access root-detection bypass (SukiSU Ultra / KernelSU) — session log

Date: 2026-09-21. Device: `aliyss-termux` (Android 14, kernel `6.1.112-android14-11`,
aarch64, root via **SukiSU Ultra 4.1.3** — a KernelSU fork, *not* Magisk).
Access: `ssh -p 8022 u0_a393@aliyss-termux` / local Termux.

Goal: make **UBS Access** (`com.ubs.swidK2Y.android` v8.4.0, UBS Access / MOK)
run on this rooted device. Same family as AGOV (`ch.agov.accessapp`,
`agov-root-hiding.md`) and Wallet (`com.google.android.apps.walletnfcrel`,
`wallet-root-hiding.md`): file + Play Integrity + app-enumeration checks.
Symptom: **"Device not supported / rooted device"** or registration failure.

---

## 1. What UBS Access detection is

UBS Access (Swiss bank, Vasco/Mok SDK) uses local file checks for
`/system/bin/su`, `/system/xbin/su`, mount traces (`ksu`/`magisk`/`adb`/`zygisk`),
plus Play Integrity via GMS and enumeration of manager packages
(`com.sukisu.ultra`, `com.dergoogler.mmrl` etc.). Like AGOV's Nevis SDK
(`agov-root-hiding.md:15`) and Wallet's Integrity verdict
(`wallet-root-hiding.md:19`), strings are obfuscated — empirical state (section 2)
pins the vector. Same bypass stack as the other two: **Shamiko + Tricky Store +
PIF**.

## 2. Device state (read-only)

Same baseline as AGOV/Wallet:

```bash
su -c id  # u:r:ksu:s0

pm list packages | grep -iE "suki|ubs|agov|wallet"
#   com.sukisu.ultra            -> SukiSU Ultra 4.1.3
#   ch.agov.accessapp           -> AGOV v4.1.2
#   com.google.android.apps.walletnfcrel -> Wallet
#   com.ubs.swidK2Y.android     -> UBS Access 8.4.0 (target)
#   com.ubs.Paymit.android      -> Paymit (separate app)
#   com.google.android.gms      -> GMS
```

```bash
ls /data/adb  # via nsenter --mount=/proc/1/ns/mnt -- ...
#   ksu, ksud, kpm, lspd, modules, tricky_store, zygisksu, rezygisk, ...

ls /data/adb/modules
#   ... playintegrityfix, tricky_store, zygisk_shamiko (v1.2.5 414),
#   zygisksu (Zygisk Next 1.4.2), zygisk_vector (2.2), ...

cat /data/adb/tricky_store/target.txt | wc -l  # 418 after this session (417 before)
#   already contained ch.agov.accessapp and com.google.android.apps.walletnfcrel

su -c "cat /proc/<ubs-pid>/mounts" | grep -iE "ksu|magisk|adb|zygisk"
#   clean (only overlay) — kernel_umount already hides modules
```

- `/system/bin/su` is a REAL file on dm-verity read-only `/` (334952 B,
  `2009-01-01`) — same surviving signal as AGOV/Wallet (`agov-root-hiding.md:63`).
- `CONFIG_KPROBES=y` kprobe `execve("/system/bin/su")` hook live
  (`dmesg | grep "su found"`), so hiding/removing the file doesn't break root.
- `tee_status` = `teeBroken=true`, `SECURE_HW_COMMUNICATION_FAILED` — Tricky Store
  + `keybox.xml` is the attestation path (same as AGOV section 6).

## 3. What was changed (same as AGOV/Wallet)

1. **Shamiko 1.2.5 already installed** (`/data/adb/modules/zygisk_shamiko`,
   `agov-root-hiding.md:4.3` patched `20000→200000`). Covers UBS once denylisted.
2. **Added UBS Access to Tricky Store `target.txt`** — identical to AGOV
   (`agov-root-hiding.md:99`) and Wallet (`wallet-root-hiding.md:108`):
   ```bash
   su -c 'nsenter --mount=/proc/1/ns/mnt -- sh -c "
     grep -qx \"com.ubs.swidK2Y.android\" /data/adb/tricky_store/target.txt || echo \"com.ubs.swidK2Y.android\" >> /data/adb/tricky_store/target.txt
     cat /data/adb/tricky_store/target.txt | tail
   "'
   #   → 418 lines, last line com.ubs.swidK2Y.android
   ```
   `target.txt` is the Tricky Store spool — every listed package gets keystore
   attestation + bootloader-lock spoof. GMS (`com.google.android.gms`) and
   `com.android.vending` already in `target.txt` (lines 4/2), so no extra add
   needed for UBS (unlike Wallet where they were explicitly ensured).
3. **Verified UBS is denied root** — not in `allowlist` `strings` (only AGOV
   appears), so default `allow_su=0` (SukiSU manager shows untoggled). Same
   correct state as AGOV `allow_su=0 umount_modules=1 use_default=1`
   (`agov-root-hiding.md:231`) and Wallet. Manager UI untoggled == denied.
   If ever toggled on, deny it again — root-granted apps cannot be hidden.
4. **Deliberately did NOT touch** `su_compat`, allowlist binary, or SUSFS — same
   rationale as AGOV (`agov-root-hiding.md:105`).

## 4. Shamiko patch (same as AGOV)

Shamiko 1.2.5 aborts on SukiSU `KSU_KERNEL_VER_CODE=40796` (`>=20000` check).
Patched already for AGOV:

```bash
sed -i 's/\[ "$KSU_KERNEL_VER_CODE" -ge 20000 \]/[ "$KSU_KERNEL_VER_CODE" -ge 200000 ]/' customize.sh
sha256sum customize.sh | awk '{print $1}' > customize.sh.sha256
# rezip deflate, ksud module install — see agov-root-hiding.md:4.2-4.4
```

## 5. Allowlist

`/data/adb/ksu/.allowlist` (776 B `app_profile`, magic `0x7f4b5355`):
only AGOV has an explicit entry; Wallet and UBS are default-deny (no strings
match, `COUNT_UBS=0`). Default-deny + `kernel_umount` + Shamiko is the same
effective state as AGOV's explicit `allow_su=0 umount_modules=1`. Verify via
manager UI (untoggled) or `strings`.

## 6. State after

| Item | State |
|---|---|
| Shamiko v1.2.5 | ✅ installed (from AGOV) |
| AGOV `ch.agov.accessapp` in `target.txt` | ✅ line 417 |
| Wallet `com.google.android.apps.walletnfcrel` in `target.txt` | ✅ line 5 |
| UBS `com.ubs.swidK2Y.android` in `target.txt` | ✅ added line 418 |
| UBS `allow_su` | ✅ 0 (default deny, not in allowlist) |
| `kernel_umount`/`selinux_hide` | ✅ on |

## 7. Next steps / fallbacks (same order as AGOV:7.3)

1. Reboot only if Shamiko was fresh (not needed now); `sv up sshd` after.
2. Re-test UBS: force-stop + launch (`monkey -p com.ubs.swidK2Y.android -c android.intent.category.LAUNCHER 1` or launcher icon), clear data (`pm clear com.ubs.swidK2Y.android`) if cached verdict.
3. If still detected: **HMA** via Vector (hide SukiSU/MMRL/Tricky/Termux from UBS) → remove `/system/bin/su` at boot (`post-fs-data.sh`) → SUSFS kernel last resort.

## 8. Commands

```bash
su -c 'nsenter --mount=/proc/1/ns/mnt -- cat /data/adb/tricky_store/target.txt' | grep -E "agov|wallet|ubs"
su -c 'nsenter --mount=/proc/1/ns/mnt -- ls -l /data/adb/modules/zygisk_shamiko'
pm path com.ubs.swidK2Y.android
su -c 'nsenter --mount=/proc/1/ns/mnt -- strings /data/adb/ksu/.allowlist | grep -i agov'
```
