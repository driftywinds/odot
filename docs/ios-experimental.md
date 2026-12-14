# iOS — experimental, unsupported

> **iOS is experimental and will never be first-party supported.** Odot's
> production line is Android. The iOS target exists so the maintainer can build a
> sideloadable IPA by hand for their own device, and it is not published to the
> App Store. Do not add iOS support work, iOS fixes for other people, or an iOS
> CI gate unless someone explicitly asks for it.

The workflow is `.github/workflows/release-ios.yml`. It runs **only on
`workflow_dispatch`** — never on a `v*` tag push — and it appends its downloads to
the same GitHub release the Android `Release` workflow creates for that tag.

## What it produces

| Asset | What it is |
| --- | --- |
| `odot-<version>-ios.ipa` | Release build, **ad-hoc signed**, arm64 |
| `SHA256SUMS-ios` | SHA-256 of the IPA |

It needs **no repository secrets**. There is no Apple Developer account, no
certificate, no provisioning profile and no App Store Connect key anywhere in
CI: `flutter build ios --release --no-codesign` builds the app, `codesign -s -`
gives every nested framework an ad-hoc signature, and the sideloader replaces
that signature with your own Apple ID's certificate at install time.

## Version mapping

Identical to Android, with one iOS-only rule: `CFBundleShortVersionString` takes
three integers, so a `-dev` suffix is stripped for the marketing version while the
full tag is still compiled into the app.

| Dispatch / tag | `CFBundleShortVersionString` | `CFBundleVersion` | `ODOT_BUILD` |
| --- | --- | --- | --- |
| `v1.9.10` | `1.9.10` | workflow `run_number` | `1.9.10` |
| `v1.9.10-dev6` | `1.9.10` | workflow `run_number` | `1.9.10-dev6` |

`ODOT_BUILD` is what the diagnostics report and About show, so a dev build is
still identifiable on the device. Diagnostics turn on automatically for `-dev`,
exactly like Android. The job fails if the built `Info.plist` does not carry the
dispatched version, so a silent fallback to `pubspec.yaml` cannot ship.

## Sideloading

The IPA works with anything that re-signs: **Sideloadly**, **AltStore Classic**,
**SideStore**, and paid-certificate tools such as **Feather** and **ESign**.

### Sideloadly (Windows, shortest path)

1. Install **iTunes** and **iCloud** from [apple.com](https://www.apple.com/itunes/)
   — not the Microsoft Store builds.
2. Connect the iPhone by USB and tap **Trust This Computer**.
3. Download `odot-<version>-ios.ipa` from the release page.
4. Open Sideloadly, plug in your Apple ID, drag the IPA in, start.
   With two-factor authentication on, use an **app-specific password** from
   [appleid.apple.com](https://appleid.apple.com) instead of your real password.
5. On the phone (iOS 16+): **Settings → Privacy & Security → Developer Mode → on**,
   then restart.
6. If the app is untrusted: **Settings → General → VPN & Device Management → trust
   your developer certificate**.

### AltStore Classic / SideStore

Install AltStore with AltServer on the PC (or SideStore on the device with a
pairing file), then **My Apps → + → select the IPA**. AltStore refreshes the
signature automatically over Wi-Fi; SideStore requires the companion VPN.

### Free versus paid Apple ID

| | Free Apple ID | Paid membership |
| --- | --- | --- |
| Signature lifetime | 7 days | 1 year |
| Sideloaded apps at once | 3 | 100 |
| Need to re-sign | weekly | yearly |

A free account is enough to run Odot on a device. Nothing about the build changes
with a paid account — the signing happens on your side either way.

## What is known to be unverified or missing

iOS native code was never compiled before this workflow existed, so treat the
first dispatch as the real test. Known gaps, in the order they will bite:

- **The Xcode project has no CocoaPods history.** `ios/Podfile` is committed as
  the standard Flutter template. Flutter 3.50 uses Swift Package Manager for the
  eleven plugins that ship `Package.swift`, and CocoaPods for `flutter_js`, which
  ships only a podspec — a mixed build that needs the Podfile to exist. If
  `pod install` or the Swift compile fails, the log is the source of truth; the
  likely knob is `use_frameworks!` in the Podfile.
- **Widget, quick-add popup and exact alarms are Android-only.** The iOS side has
  no widget extension and no App Group, so `home_widget` calls in the app can
  no-op or throw.
- **Notification foreground behaviour is untested.** `Runner/AppDelegate.swift`
  does not set `UNUserNotificationCenter.delegate`; `flutter_local_notifications`
  needs it for foreground presentation.
- **No push, no TestFlight, no App Store.** Not wanted.
- The 1024 app icon contains alpha, which would block App Store validation. It is
  harmless for sideloading and is deliberately not fixed.

## Releasing an IPA

1. Dispatch **Release iOS (experimental)** with the version tag, from the commit
   you want. Dispatch it *after* the Android release exists, so this run only
   appends to it.
2. Watch the run: the toolchain printout, the test step, the version check and the
   `unzip -l` listing are the evidence.
3. Download the IPA from the release page and sideload it.
