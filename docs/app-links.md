# Android App Links (app.sudarad.io ↔ the app)

Tapping a `https://app.sudarad.io/...` link (a shared report/study, a
support ticket, a notification's web fallback URL) opens directly in the
app instead of the browser, landing on the matching in-app screen. See
`AndroidManifest.xml`'s `autoVerify` intent-filter and
`app_router.dart`'s `_remapWebPath`/pending-deep-link handling.

## How it's verified

Android checks `https://app.sudarad.io/.well-known/assetlinks.json`
(deployed from `sudarad-frontend`'s `public/.well-known/assetlinks.json`,
served as-is by nginx's `try_files` — confirmed it doesn't fall through
to the SPA's `index.html` rewrite) against the certificate that actually
signed the installed APK, at install time. If it doesn't match, the link
just opens in the browser instead of the app — no error, no crash, just
silently not-deep-linking. That's the one thing to check if App Links
"stop working" after a signing change.

## The fingerprint currently deployed

`80:48:FD:1A:2A:26:9D:CC:80:7D:26:15:30:9D:50:01:0D:AA:9C:DF:84:32:6A:CE:06:6C:32:D8:FE:F2:2F:EA`

This is the **upload key**'s SHA-256 (`android/sudarad-upload.jks`, the
key `deploy-play-store.yml`'s CI signs release bundles with before
uploading to Play).

**If Play App Signing is enabled for `io.sudarad.app`** (the default for
any Play Console app created after August 2021, and very likely the case
here) — Google re-signs the App Bundle with its own certificate before
it reaches a single device, and *that* certificate, not the upload key,
is what real users' phones actually check against. In that case:

1. Play Console → your app → **Setup → App integrity** → "App signing
   key certificate" → copy the **SHA-256 certificate fingerprint**.
2. Add it as a second entry in `sha256_cert_fingerprints` in
   `sudarad-frontend/public/.well-known/assetlinks.json` (the array
   supports multiple fingerprints — keep the upload-key one too, it's
   harmless and covers a locally-signed release/debug build if you ever
   test against one).
3. Deploy the frontend.

## Verifying it's actually working

- `https://app.sudarad.io/.well-known/assetlinks.json` should return the
  JSON above (or the two-fingerprint version) with `Content-Type:
  application/json`.
- Once a build with the new manifest is installed via Play (internal
  track counts — a sideloaded/adb-installed debug APK does **not**,
  Android only runs the verification for Play-installed apps), check
  `adb shell pm get-app-links io.sudarad.app` — `app.sudarad.io` should
  show `verified`, not `legacy_failure` or `none`.
- Google's own tester: https://developers.google.com/digital-asset-links/tools/generator
