# GOOGLE_PLAY_REQUIREMENTS

Verified on **2026-12-06** against Google's own pages (links below). Policies move: re-check before every release.

| Requirement | What Google says (2026-12-06) | State in this repo |
|---|---|---|
| **Target API level** | New apps and app updates must target **Android 16 (API 36)** or higher (deadline 2026-08-31; extension to 2026-11-01 has passed). Source: [Target API level requirements](https://support.google.com/googleplay/android-developer/answer/11926878) | **Done & verified**: debug APK badging shows `targetSdkVersion='36'`, `compileSdkVersion='36'`, `minSdkVersion` 24 (Godot 4.7 defaults) |
| **16 KB memory page size** | Apps targeting Android 15+ must support 16 KB pages on 64-bit devices; from **2027-02-01** updates that don't can't be released. Source: [Support 16 KB page sizes](https://developer.android.com/guide/practices/page-sizes) | **Verified on the built APK**: every `LOAD` segment of `libgodot_android.so` and `libc++_shared.so` has alignment `0x4000` (16 KB) and `zipalign -c -P 16` passes. Godot 4.3 could NOT satisfy this, which is why the project moved to Godot 4.7. Not verified on a real 16 KB device |
| **64-bit / ARM64** | 64-bit code required | Export contains only `arm64-v8a` (checked with `aapt2 dump badging`: `native-code: 'arm64-v8a'`). armeabi-v7a / x86 deliberately excluded |
| **Android App Bundle** | New apps must be published as AAB | `scripts/build_android.sh aab` builds `kat13-release.aab` (see TEST_REPORT for the exact result) |
| **Play Billing Library** | Official pages show a banner "By Aug 31, 2026 all new apps and updates must use Billing Library **8 or later**", while the deprecation table on the same site still lists v7 → 2026-08-31 and v8 → 2027-08-31. Sources: [deprecation FAQ](https://developer.android.com/google/play/billing/deprecation-faq), [integrate guide](https://developer.android.com/google/play/billing/integrate) | **Not integrated yet** (by design: monetisation comes after the playable prototype). Decision for the monetisation stage: use the newest stable library (**9.x or at least 8.x**), never 7.x; declare the manifest version entry; re-read the table at that time |
| **Signing** | Play App Signing; upload key is yours | `build_android.sh` signs the AAB with the key in `GODOT_ANDROID_KEYSTORE_RELEASE_*` env vars. Without them it generates a throw-away **TEST** key in git-ignored `secrets/` — such a bundle must not be uploaded as a real release |
| **Version management** | `versionCode` must increase for each upload | `version.properties` (VERSION_NAME / VERSION_CODE) is the single source; the build script writes it into `export_presets.cfg` |
| **Package name** | permanent after first upload | `app.kat13.missingfloor` is a **placeholder**: change to a domain you own before the first upload (it cannot be changed afterwards) |
| **Permissions** | minimal | none requested in V0.1 (offline game). Later: `INTERNET` + `AD_ID` (ads), billing |
| **Privacy policy / Data safety / content rating / store listing** | required in Play Console | **Not started** (monetisation/release stages). Technical inventory will be derived from the SDKs actually added |
| **Ads (AdMob)** | test ads only during development; consent (UMP) for EEA/UK; no ads on scary scenes (project rule) | **Not started** — after the playable prototype is verified on devices |

## Things only a device/Play Console can confirm (not done)
* Installing and playing the APK on real phones (no device, no emulator/KVM available in the build container).
* Pre-launch report, Android vitals, 16 KB device test (e.g. Pixel with 16 KB developer option / emulator image).
* Data-safety form, content-rating questionnaire (IARC), store listing assets.
