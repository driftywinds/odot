# Releasing

## Tester access

The Play build is available through closed testing. Send testers to
[the Play testing steps](play-listing.md#closed-testing-access): join
[otda-testers@googlegroups.com](https://groups.google.com/g/otda-testers), open the
[testing page](https://play.google.com/apps/testing/com.dw.otda), tap **Become a
tester**, then install from the link shown.

## Workflows

Two workflows, adapted from the scrobbler project:

- `.github/workflows/ci.yml` — analyze, unit tests (integration tags excluded) and
  a release APK build on every pull request and push to `main`.
- `.github/workflows/release.yml` — on a `v*` tag or by hand. Tests, then builds
  the universal APK, one APK per ABI and the Play bundle, uploads them and
  publishes a GitHub release.

**Dev builds carry one APK.** When the version contains `-dev` (for example
`1.9.9-dev6`), the workflow builds only the `arm64-v8a` APK and its checksum: it
exists to be installed on the maintainer's own phone, and the universal APK plus
the other ABIs only add minutes. Every other release still builds the universal
APK, all four ABIs and the Play bundle.

**GitHub releases stay prereleases by default.** The workflow creates them with
`prerelease: true`; do not mark one latest or clear the flag unless the user
explicitly asks for that release to be public/latest. This is deliberate: tags
are produced for testing, while promotion is a separate decision.

## iOS (experimental, unsupported)

`.github/workflows/release-ios.yml` builds a sideloadable IPA. It is
**`workflow_dispatch` only** — a `v*` tag never starts it — takes the same
`version` and `diagnostics` inputs, and appends `odot-<version>-ios.ipa` and
`SHA256SUMS-ios` to the same `v<version>` release the Android run created. Keep
that release a prerelease like every other one.

Wait for Android first: this job only adds downloads to an existing release and
deliberately does not regenerate the notes.

iOS is experimental and will never be first-party supported; Android is the
production line. The workflow needs **no secrets** — the IPA is ad-hoc signed and
the sideloader re-signs it with the user's own Apple ID. `-dev` keeps working:
`-dev` turns diagnostics on, strips the suffix from `CFBundleShortVersionString`
(Apple accepts only three integers) and leaves the full tag in `ODOT_BUILD`.

The build, the sideload steps and the known gaps are in
[ios-experimental.md](ios-experimental.md).

Add these repository secrets before the first signed release:

| Secret | What it is |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | the release keystore file, base64: `base64 -w0 release.keystore` |
| `ANDROID_KEYSTORE_PASSWORD` | the keystore's store password |
| `ANDROID_KEY_ALIAS` | the key's alias |
| `ANDROID_KEY_PASSWORD` | the key's password |

Without `ANDROID_KEYSTORE_BASE64` the release job still runs and warns: the
artifacts are then signed with the debug key, which is fine for testing and
unusable for distribution. `key.properties` and `*.keystore` are gitignored, so
the keystore only ever exists on the runner.
