# sudarad_mobile

Sudarad mobile companion app (Android) — Center Admin / Technician / Radiologist flows on Riverpod + go_router + Dio, native Kotlin DICOM listener and USB-C Ethernet detection, chunked upload pipeline persisted via Hive.

## Local setup

- `flutter pub get`
- Firebase: place a `google-services.json` (project `sudarad-6cc9f`, package `io.sudarad.app`) at `android/app/google-services.json` — gitignored, ask a project admin for it.
- Release builds: copy `android/key.properties.example` to `android/key.properties` and fill in the real values, with the keystore file path pointed at your local copy of the upload keystore (also gitignored — never commit it).

## Play Store deploy (GitHub Actions)

`.github/workflows/deploy-play-store.yml` builds a signed release App Bundle and uploads it to the Play Console's **internal testing** track whenever a `v*` tag is pushed (e.g. `git tag v1.0.0 && git push origin v1.0.0`). Promoting to production is a manual step in Play Console.

**One-time manual prerequisites** (the Play Publisher API can't bootstrap these):
1. Create the app listing in Play Console (package `io.sudarad.app`) under the T2h2Soft developer account, and upload one release by hand — the API can only publish to an app/track that already exists.
2. Play Console → Setup → API access → link/create a Google Cloud service account → grant it **Release Manager** access → download its JSON key.

**Required GitHub Actions secrets** (Settings → Secrets and variables → Actions):

| Secret | What it is |
|---|---|
| `FIREBASE_GOOGLE_SERVICES_JSON_BASE64` | `base64 -w0 android/app/google-services.json` |
| `ANDROID_KEYSTORE_BASE64` | `base64 -w0 sudarad-upload.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | keystore password |
| `ANDROID_KEY_ALIAS` | `sudarad-upload` |
| `ANDROID_KEY_PASSWORD` | key password (same as store password for this PKCS12 keystore) |
| `PLAY_SERVICE_ACCOUNT_JSON` | full contents of the Play Console service-account JSON key from step 2 above |
