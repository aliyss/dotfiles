# Dual Bluetooth audio (same audio on two headphones) — session log

Date: 2026-10-06. Device: `aliyss-termux` / **Nothing Phone (3a)** (`A059`, `Asteroids`,
Nothing OS 3.1 `V3.1-250610-1841`, Android 15 / SDK 35, build `AQ3A.241015.001`,
vendor base `UKQ1.241011.001` = Android 14, kernel `6.1.112-android14-11`, aarch64,
root via **SukiSU Ultra v4.2.0** — a KernelSU fork, *not* Magisk).
Access: local Termux (this session) / `ssh -p 8022 u0_a393@aliyss-termux`.

Goal: connect **two headphones** and play the **same audio on both**.

---

## Verdict

| Route | Works here? |
|---|---|
| Two classic **A2DP** headphones at once (what Samsung calls "Dual audio") | ❌ not on this ROM — the BT stack only ever has one active A2DP source stream and Nothing OS ships no dual-audio feature |
| **LE Audio "Audio sharing" (Auracast broadcast source)** — the AOSP way to put one stream on *many* headphones | ❌ shipped but **switched off in the ROM** (read-only build flag); root could not flip it |
| LE-Audio/Auracast headphones + an external Auracast transmitter | ✅ would work, but it is hardware, not the phone |
| A phone whose ROM enables it (Pixel "Audio sharing", Samsung "Dual audio") | ✅ |

Two things to keep apart (both are needed for the Android-native route):

1. **The phone must be able to broadcast** (LE Audio *broadcast source* / Auracast
   transmitter). This is what this ROM disables.
2. **The headphones must be able to receive a broadcast** (Auracast / LE Audio
   broadcast sink). Two ordinary BT (A2DP) headsets can never do this, no matter
   what the phone does.

No change was left on the device by this session — every experiment was reverted
(section 4). Bluetooth was toggled off/on a few times while testing.

---

## 1. Root on this phone (reminder)

The Termux `su` wrapper still fails ("No su program found …", see
`revanced-sukisu.md`); real root goes through `ksud`:

```bash
# helper used in this session
cat > /tmp/rootcmd.sh <<'EOF'
#!/data/data/com.termux/files/usr/bin/sh
/system/bin/linker64 /data/data/com.termux/files/home/sukisu-mgr/lib/arm64-v8a/libksud.so debug su -g
EOF
chmod +x /tmp/rootcmd.sh
printf 'id\n' | /tmp/rootcmd.sh        # uid=0(root) … context=u:r:ksu:s0
```

Notes for anything run through it:

- the root shell has **no PATH** — use `/system/bin/<tool>` absolute paths
  (or `export PATH=/system/bin:/system/xbin` at the top of the script);
- `uiautomator` additionally needs `/apex/com.android.art/bin` on PATH
  (it `exec`s `app_process`, otherwise "inaccessible or not found");
- `setprop` on a `persist.*` key works from here and is stored in
  `/data/property/persistent_properties` (survives reboot).

---

## 2. Device state (read-only)

```bash
getprop ro.product.brand_device_name       # Nothing Phone (3a)
getprop ro.build.version.release           # 15   (SDK 35)
getprop ro.bluetooth.library_name          # libbluetooth_qti.so
getprop | grep -E "bap|broadcast|a2dp"
#   bluetooth.profile.bap.broadcast.source.enabled = true      <- profile prop
#   bluetooth.profile.bap.broadcast.assist.enabled = true      <- Auracast assistant (receive side)
#   persist.bluetooth.broadcast_ui                 = false     <- Nothing ships the UI OFF
#   persist.bluetooth.a2dp_offload.cap             = sbc-aac-aptx-aptxhd-ldac
#   persist.vendor.qcom.bluetooth.a2dp_mcast_test.enabled = false
#   ro.bluetooth.leaudio_offload.supported         = true
```

```bash
dumpsys bluetooth_manager | sed -n '/AdapterProperties/,/^$/p'
#   MaxConnectedAudioDevices: 5        <- 5 may be *connected*, only one gets media
#   A2dpOffloadEnabled: true
dumpsys bluetooth_manager | sed -n '/Enabled Profile Services:/,/^$/p'
#   A2DP, AVRCP, AVRCP_CONTROLLER, LE_AUDIO_BROADCAST_ASSISTANT, BATTERY,
#   CSIP_SET_COORDINATOR, HAP_CLIENT, HEADSET, HEARING_AID, HID_*, GATT,
#   LE_AUDIO, LE_CALL_CONTROL, MAP, MCP_SERVER, OPP, PAN, PBAP, SAP, VOLUME_CONTROL
#   -> no LE_AUDIO_BROADCAST (the broadcast *source* profile)
```

**A2DP is single-stream here.** Both vendor HAL policies define exactly one A2DP
output path — `mixPort name="a2dp output"` → `devicePort tagName="BT A2DP Out"`
(`/vendor/etc/a2dp_audio_policy_configuration.xml` and the same names in
`bluetooth_qti_audio_policy_configuration.xml`) — and the BT stack binary has no
dual-sink code path at all:

```bash
grep -aoh "[a-zA-Z_]*multicast[a-zA-Z_]*" /apex/com.android.btservices/lib64/libbluetooth_jni.so | sort -u
#   pan_mcast_filt_ind_cb, bnepu_process_multicast_filter_rsp, … (BNEP/PAN only)
```

`libbluetooth_qti.so` (the name in `ro.bluetooth.library_name`) is not on the device
— `find /vendor /system /system_ext /product /odm /apex /data/adb -name libbluetooth_qti.so`
is empty — so the running stack is the AOSP one from the `com.android.btservices` apex,
and `persist.vendor.qcom.bluetooth.a2dp_mcast_test.enabled=false` is a dead prop here.

**The controller itself is Auracast-capable.** From the HCI dumpsys data:

```bash
dumpsys bluetooth_manager | grep le_local_supported_features
#   le_local_supported_features: 6317880244735  = 0x5beff01f9ff
```

Bits set include 12 (LE Extended Advertising), 13 (LE Periodic Advertising),
28/29 (CIS Central/Peripheral), **30 (Isochronous Broadcaster)**,
31 (Synchronized Receiver), 33/34/35 (host support) — i.e. the chip can transmit a
BIS (broadcast isochronous stream). So this is a ROM/software decision, not a
missing radio feature.

**Nothing's Settings app contains the whole Auracast UI** (it is AOSP Settings,
just gated):

```bash
dumpsys package com.android.settings | grep -iE "broadcast|audio_sharing"
#   android.settings.MEDIA_BROADCAST_DIALOG         -> Settings$BluetoothBroadcastActivity
#   com.android.settings.BLUETOOTH_AUDIO_SHARING_SETTINGS
#        -> connecteddevice.audiosharing.AudioSharingActivity
#   android.settings.BLUTOOTH_FIND_BROADCASTS_ACTIVITY -> Settings$BluetoothFindBroadcastsActivity
#   com.android.settings.action.BLUETOOTH_LE_AUDIO_SHARING_STOP -> AudioSharingReceiver
```

plus all `audio_sharing_*` / `bluetooth_broadcast_*` strings
("Audio sharing supports Auracast", "Broadcast source", stream/password dialogs…)
and the classes `AudioSharingDashboardFragment`, `AudioSharingUtils`,
`AudioSharingDialog`, `AudioSharingSwitchBarController`, … in `NothingSettings.apk`.

---

## 3. Why the UI is hidden (the actual gate)

From AOSP (`frameworks/base/packages/SettingsLib/…/bluetooth/BluetoothUtils.java`),
which is what this Settings build runs (abridged — the real code uses
`BluetoothStatusCodes.FEATURE_SUPPORTED`):

```java
public static boolean isAudioSharingUIAvailable(Context context) {
    return isAudioSharingEnabled()
        || (context != null && isAudioSharingPreviewEnabled(context.getContentResolver()));
}

public static boolean isAudioSharingEnabled() {          // main path
    return Flags.enableLeAudioSharing()
        && adapter.isLeAudioBroadcastSourceSupported()  == FEATURE_SUPPORTED
        && adapter.isLeAudioBroadcastAssistantSupported() == FEATURE_SUPPORTED;
}

public static boolean isAudioSharingPreviewEnabled(ContentResolver cr) {   // dev-option path
    return Flags.audioSharingDeveloperOption()
        && Settings.Global.getInt(cr, "bluetooth_le_audio_sharing_ui_preview_enabled", 0) == 1
        && adapter.isLeAudioBroadcastSourceSupported()  == FEATURE_SUPPORTED
        && adapter.isLeAudioBroadcastAssistantSupported() == FEATURE_SUPPORTED;
}
```

On this ROM the aconfig flag behind the main path is pinned off:

```bash
device_config list  | grep sharing
#   pixel_cross_device_control/com.android.settingslib.flags.enable_le_audio_sharing=false   <- the gate
#   pixel_cross_device_control/com.android.settingslib.flags.legacy_le_audio_sharing=false
#   pixel_cross_device_control/com.android.settingslib.flags.enable_le_audio_qr_code_private_broadcast_sharing=false
device_config put pixel_cross_device_control \
    com.android.settingslib.flags.enable_le_audio_sharing true   # accepted, ignored
device_config get pixel_cross_device_control \
    com.android.settingslib.flags.enable_le_audio_sharing
#   false                                    <- read-only flag, release-config pinned
device_config delete pixel_cross_device_control \
    com.android.settingslib.flags.enable_le_audio_sharing
#   Failed to delete … from pixel_cross_device_control   <- nothing to delete: no override row
```

The framework-side half of the check (`AdapterService.isLeAudioBroadcastSourceSupported()`)
needs `mAdapterProperties.isLePeriodicAdvertisingSupported() &&
isLeExtendedAdvertisingSupported() && isLeIsochronousBroadcasterSupported()`; in the Java
layer those come from `BT_PROPERTY_LOCAL_LE_FEATURES`
(`AdapterProperties.updateFeatureSupport`), which the dumpsys does not print — so the
running BT service's own verdict cannot be read off the device, but the read-only flag
above already closes the door on its own.

---

## 4. What was tried, and what it did (all reverted)

| Change | Result |
|---|---|
| `setprop persist.bluetooth.broadcast_ui true` + Settings restart | **No effect.** A/B'd: with `true` *and* with `false` the exported `AudioSharingActivity` starts and loads `AudioSharingDashboardFragment` identically. Reverted to `false` (Nothing's shipped value). |
| `device_config put bluetooth … audio_sharing_developer_option true` (+ `pixel_cross_device_control`) | Accepted, but the dashboard tile still logs `AudioSharingDevicePrefController: Skip onStart(), feature is not supported.` Deleted again. |
| `settings put global bluetooth_le_audio_sharing_ui_preview_enabled 1` (the dev-option preview key) | No effect. Deleted. |
| Bluetooth off/on (`svc bluetooth disable/enable`) between tests | Profile list unchanged — no `LE_AUDIO_BROADCAST` after the restart either. |

Diagnostic that shows the gate (fresh Settings process, then open the *Connected devices*
dashboard):

```bash
su -c '/system/bin/am force-stop com.android.settings; /system/bin/am start -n com.android.settings/.Settings\$ConnectedDeviceDashboardActivity'
su -c '/system/bin/logcat -d | /system/bin/grep AudioSharingDevicePref'
#   D AudioSharingDevicePrefController: Skip onStart(), feature is not supported.
```

Whereas the screen itself is reachable (it just has nothing to drive):

```bash
su -c '/system/bin/am start -a com.android.settings.BLUETOOTH_AUDIO_SHARING_SETTINGS'
#   SettingsActivity: Switching to fragment …audiosharing.AudioSharingDashboardFragment
#   AudioSharingUtils: fetchConnectedDevicesByGroupId: {}
```

---

## 5. Options that would actually work

1. **Hardware.** A Bluetooth *transmitter* that itself supports two simultaneous
   headphones (phone → USB-C/3.5 mm → transmitter → headset A + headset B), or simply a
   wired splitter. Works with any headphones, independent of the phone's ROM.
2. **Auracast the other way round.** A small Auracast/LE-Audio transmitter dongle
   broadcasting to two Auracast-capable headphones — again no phone support needed.
3. **A phone that enables it.** Samsung "Dual audio" (two A2DP devices, phone menu
   toggle) or a device that ships Android's Audio sharing (Pixel, with LE Audio /
   Auracast headphones — Google expanded this across devices in Sep 2025). Nothing OS
   here is Android 15 and the flag is off.
4. **Wi-Fi relays** (`AudioRelay`, `SoundSeeder`, …) move audio to a *second device* —
   they cannot give this phone a second A2DP stream.
5. **Push on this phone (untested, next step).** The read-only flag values live in
   `/system/etc/aconfig_flags.pb` (451 KB, contains `enable_le_audio_sharing`); a
   KSU/Magisk module could bind-mount a patched copy over it and reboot. That is a
   system-level change to aconfig storage, unverified, and it would still only pay off
   with Auracast-capable headphones. `/metadata/aconfig/{flags,maps}` are empty here, so
   there is no runtime override for a read-only flag to write into.

---

## 6. Apps — what exists online (checked 2026-10-06)

Short answer: **no app can do this on this phone.** Two independent reasons.

**a) The platform only allows it for privileged apps *and* with vendor support.**
Android's [Combined audio device routing](https://source.android.com/docs/core/audio/combined-audio-routing)
(Android 12+) removed the "one device per type" limit, but only through *system* APIs
(`AudioManager.setPreferredDevicesForStrategy`, needs `MODIFY_AUDIO_ROUTING`) and only if
the **vendor audio HAL reports dynamic profiles and multiple A2DP outputs**. This ROM's
Bluetooth audio policy defines exactly one A2DP output, so a normal app has no second
route to select. (Root/Shizuku could call that API, but there is still only one A2DP
stream to hand out.)

**b) There is no second-A2DP-stream feature in this build at all.** The Bluetooth
stack's own flag files on the phone — `/apex/com.android.btservices/etc/flag.val` and
`aconfig_flags.pb` — contain no multi-device / A2DP-multicast flag (only HFP + LE-Audio
entries such as `auto_connect_on_multiple_hfp_when_no_a2dp_device`,
`leaudio_multicodec_aidl_support`). Nothing to switch on.

**What Play Store "dual audio" apps really are**

| App / class | What it actually does | Works here? |
|---|---|---|
| "Dual Audio" / "Split Music Player"-style apps (≈2.5★) | split the stereo channels, or play two *songs* over one output | ❌ one device only |
| Samsung "Dual audio" tutorials/apps | just open Samsung's built-in menu (Galaxy-only ROM feature) | ❌ |
| `Lesser AudioSwitch` and output-switcher apps | *switch* the single output between speaker/headset/BT | ❌ not two at once |
| `AmpMe`, `SoundSeeder`, `Easy Jam` | Wi-Fi sync across **several phones**; each phone plays to its own headphones | ⚠️ needs a 2nd phone |

**Root / Magisk route:** searched; no module gives a second A2DP sink. The "Dual
Speaker" modules that do exist patch the speaker + earpiece mixer path in the audio HAL,
not Bluetooth.

**Google's own device list** (["LE Audio Auracast support expands"](https://blog.google/products-and-platforms/platforms/android/le-audio-auracast-support/), 2025-09-03):
Auracast-capable Pixels, Samsung Galaxy phones, Xiaomi devices, Sony headphones. Nothing
is not on it, and the Nothing community thread for Phone (3)/(3a) reaches the same
conclusion.

So the only real fixes stay the ones in §5: a hardware Bluetooth transmitter/splitter (or
an Auracast transmitter + Auracast headphones), a different phone, the untested
`aconfig_flags.pb` patch, or a two-phone Wi-Fi app.

---

## 7. This user's actual headphones (checked 2026-10-06)

| Device | MAC | Codecs it offers | Auracast sink? |
|---|---|---|---|
| **Sony ULT WEAR** (WH-ULT900N) | `A8:E6:E8:61:5D:5B` | SBC, AAC, **LDAC** | ❌ no LE Audio at all |
| Apple earbuds, bonded as **“Aliyss' Basilisk 🐍”** (Apple OUI `BC:80:4E`, SDP manufacturer 76 = Apple, model id **8231**) | `BC:80:4E:D5:FE:95` | SBC, AAC + Apple vendor codec | ❌ (Apple does not do Auracast) |

So the aconfig/flag route (§5.5) is pointless with this gear: neither set of
headphones can act as a broadcast sink, and the Auracast path only pays off with
Auracast-capable headphones.

### Proof of the single-stream behaviour, from this phone's own log

Both headsets were connected at the same time — and only one got the audio:

```
19:31:16:443 BluetoothActiveDeviceChanged for A2DP, null -> XX:XX:XX:XX:FE:95   (Apple)
19:31:16:488 BT connected: … FE:95 … codec=AUDIO_FORMAT_AAC
19:31:21:867 BluetoothActiveDeviceChanged for A2DP, FE:95 -> XX:XX:XX:XX:5D:5B (Sony)
19:31:21:886 A2DP device addr=XX:XX:XX:XX:FE:95 made unavailable
19:31:22:008 A2DP sink device addr=XX:XX:XX:XX:5D:5B now available  (codec=AUDIO_FORMAT_LDAC)
```

and the live state a minute later:

```
Profile: A2dpService
  mActiveDevice: XX:XX:XX:XX:5D:5B        # one active device, not two
  mMaxConnectedAudioDevices: 5            # 5 may be *connected*; only one gets media
  APM Connected device (A2DP sink only):  type:0x80 (bt_a2dp) addr:0x80:A8:E6:E8:61:5D:5B
  STREAM_MUSIC … Devices: bt_a2dp(80)
Profile: LeAudioService
  isDualModeAudioEnabled: false
```

👉 Both can be *connected*; whichever one you pick in Bluetooth settings takes the
music and the other goes silent. Never both at once.

### What works with exactly this gear

A **USB-C Bluetooth transmitter with dual link** (two headphones at once) plugged into
the phone: pair the ULT WEAR and the AirPods to the transmitter, and both hear the phone
(this is also what Avantree's own guide recommends — e.g. Avantree C51, with passthrough
charging). The phone's port supports it: `dumpsys usb` → `supported_modes=dual, audio_acc`.
Caveats: only the first headphone's mic works (no mic on the Sony anyway), and latency
between the two pairs can differ slightly. A second, cheaper option: 3.5 mm/USB-C
splitter for two wired headphones (this phone has **no** 3.5 mm jack, so an adapter is
needed).

---

## 8. Command reference

```bash
# root (the fish `su`/`sudo`/`tsu` functions wrap this; `su -c 'cmd'` works)
printf 'id\n' | /system/bin/linker64 ~/sukisu-mgr/lib/arm64-v8a/libksud.so debug su -g

# NOTE: the root shell has no PATH — use /system/bin/<tool> (or export PATH first)
su -c '/system/bin/dumpsys bluetooth_manager' | /system/bin/sed -n '/AdapterProperties/,/^$/p'
su -c '/system/bin/dumpsys bluetooth_manager' | /system/bin/sed -n '/Enabled Profile Services:/,/^$/p'
su -c '/system/bin/dumpsys bluetooth_manager' | /system/bin/grep -E "le_local_supported_features|Le Audio Broadcaster" -A2

# hidden Audio-sharing screens (open, but unsupported on this ROM)
su -c '/system/bin/am start -a com.android.settings.BLUETOOTH_AUDIO_SHARING_SETTINGS'  # settings screen
su -c '/system/bin/am start -a android.settings.MEDIA_BROADCAST_DIALOG'                # broadcast dialog
su -c '/system/bin/am start -a android.settings.BLUTOOTH_FIND_BROADCASTS_ACTIVITY'     # join a broadcast

# is it available?
su -c '/system/bin/device_config get pixel_cross_device_control com.android.settingslib.flags.enable_le_audio_sharing'
su -c '/system/bin/logcat -d | /system/bin/grep AudioSharingDevicePref'
```

Sources: AOSP `BluetoothUtils.isAudioSharingUIAvailable/isAudioSharingEnabled`
(SettingsLib), `Config.java` / `AdapterService.java` (`isLeAudioBroadcastSourceSupported`,
`LeAudioService.isBroadcastEnabled`) and `AudioSharingDevicePreferenceController`
(packages/apps/Settings) — all on `android.googlesource.com`; the Nothing community
thread *"Enable Bluetooth LE Audio Broadcast (Auracast)"* (2025-08) reaches the same
conclusion for Phone (3)/(3a): LE Audio is present but the feature is not enabled. App /
module check (2026-10): AOSP combined-audio-routing doc, Google's
[LE Audio Auracast device list](https://blog.google/products-and-platforms/platforms/android/le-audio-auracast-support/),
Google's [use multiple Bluetooth audio accessories](https://support.google.com/android/answer/16550669)
help page, and the on-device Bluetooth flag files
`/apex/com.android.btservices/etc/{flag.val,aconfig_flags.pb}` (no multi-A2DP flag).
