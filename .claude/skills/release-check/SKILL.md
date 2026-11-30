---
name: release-check
description: Use before building a release, uploading to TestFlight/App Store or Google Play, or when asked whether the voice app is ready to ship. A checklist for permissions, privacy labels, signing, versioning and the Codemagic iOS build.
---

# Release checklist for voice_app

Go through every item and report each one as **pass**, **fail** or **not applicable**, with the evidence (file and line, or command output). Don't skip items.

## 1. Code health
- [ ] `flutter analyze`: 0 issues. `flutter test`: all green.
- [ ] DSP validation (voice-dsp skill) passes and matches `baseline.json`.
- [ ] No `print`/debug logging of audio or user data; no TODOs marked `release-blocker`.

## 2. Privacy (the app collects nothing)
- [ ] Android: the release manifest has no `INTERNET` permission; only `RECORD_AUDIO` (+ `POST_NOTIFICATIONS` for reminders).
- [ ] No analytics, crash or ad SDKs in `pubspec.lock` (search the lockfile).
- [ ] iOS `Info.plist`: `NSMicrophoneUsageDescription` in en and nl (InfoPlist.strings), in plain friendly language.
- [ ] iOS `PrivacyInfo.xcprivacy` is present, with no tracking domains and required-reason APIs declared.
- [ ] App Store privacy label: "Data Not Collected". Google Play Data Safety: no data collected or shared.

## 3. Safety and claims
- [ ] Onboarding shows the "educational, not medical advice" disclaimer.
- [ ] Daily limit, warm-up and strain warning work (manual test).
- [ ] Store texts make no medical or guaranteed-outcome claims.
- [ ] All shipped exercises have `user_reviewed: true`. Flag any with `slp_reviewed: false` to the user.

## 4. Versioning and signing
- [ ] `pubspec.yaml` `version: x.y.z+build` is bumped; the build number is higher than the last upload.
- [ ] Android: release signing comes from a keystore that is **not** committed (`key.properties` is gitignored); target SDK meets the current Play requirement.
- [ ] iOS: built on Codemagic (`codemagic.yaml`), with signing through Codemagic's App Store Connect integration. No certificates in the repo.

## 5. Store listing
- [ ] App name and subtitle are final, with en and nl descriptions and screenshots.
- [ ] Age rating questionnaire done; category Health & Fitness or Education (not Medical).
- [ ] Support URL and privacy policy URL (a simple static page saying no data is collected).

## 6. Manual device test
- [ ] Fresh install, onboarding, baseline, live analyzer, one full day of exercises, progress view, then delete all data. Do this on one low-end Android phone and one iPhone (via TestFlight).
