# Google Markup (Stripped, Zero-Permission Build)

Offline, zero-permission repack of **Google Markup** (`com.google.android.markup` `1.0-232`, `minAPI 35`, `arm64-v8a`) for de-Googled Android 16 devices (tested on POCO F7 Ultra `miro` running AxionOS v2.9 Privacy).

## What Was Stripped from `AndroidManifest.xml`

| Entry | Type | Action | Reason |
|---|---|---|---|
| `com.google.android.markup.remix.permission.SAVE_STICKER` | `<permission>` + `<uses-permission>` | Removed | Pixel Remix / Sticker permission |
| `com.google.android.markup.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` | `<permission>` | Removed | Unused legacy AndroidX permission on API 35+ |
| `com.google.android.apps.pixel.creativeassistant` | `<queries>` | Removed | Pixel Studio / Creative Assistant hook |
| `com.google.android.markup.sticker.StickerActivity` | `<activity>` | Removed | Exported Pixel Sticker activity |
| `com.google.android.gms.version` | `<meta-data>` | Removed | Google Play Services metadata |
| `com.google.android.build.data.PropertiesServiceHolder` | `<service>` | Removed | Internal Google build-data service |
| `android:allowBackup` | `<application>` | Set to `false` | Disables Android backup extraction |
| `com.google.android.markup.AnnotateActivity` (`ACTION_EDIT` + `image/*`) | `<activity>` | Kept | Core screenshot crop & annotation editor |
| `androidx.core.content.FileProvider` (`@xml/file_paths`) | `<provider>` | Kept | Saving and returning edited screenshots |

### Verification (`aapt2 dump permissions`)

```text
package: com.google.android.markup
```

Zero permissions declared or requested.

## Rebuild Locally

Requires Java 21+, Android SDK `build-tools`, and your own personal release keystore (never committed to this repository).

```powershell
$env:MARKUP_KS_PASS = "<your-keystore-password>"
.\scripts\build-markup.ps1 -InputApk "C:\path\to\com.google.android.markup_1.0-232_minAPI35(arm64-v8a)(nodpi)_apkmirror.com.apk"
```

## Prebuilt APK

Download the signed `Markup-stripped-arm64.apk` and `SHA256SUMS.txt` from the **Releases** tab of this repository, then install via:

```powershell
adb install -r Markup-stripped-arm64.apk
```
