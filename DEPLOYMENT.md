# Build and deployment

## Requirements
- Flutter 3.x
- Android Studio / Android SDK
- Android device or emulator

## Commands
```bash
flutter doctor
flutter pub get
flutter analyze
flutter run
flutter build appbundle --release
```

## Server checks
Test these URLs:
- https://bdincometax.com/taxapp/api/v1/manifest.php
- https://bdincometax.com/taxapp/api/v1/download.php?module=publications&since_version=0
- https://bdincometax.com/taxapp/api/v1/download.php?module=sections&since_version=0
- https://bdincometax.com/taxapp/api/v1/download.php?module=calculator_rules&since_version=0

Each response should be JSON and contain `success: true`.
The `download.php` endpoint must return `records` as a JSON array and `version` as an integer.

## Firebase later
When Firebase is ready, add `firebase_core`, `firebase_messaging`, and `flutter_local_notifications`, configure Android/iOS app identifiers, add service files, then implement topic subscription and notification deep links. No Firebase dependency is required by this build.
