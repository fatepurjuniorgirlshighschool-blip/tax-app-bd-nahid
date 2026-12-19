# Income Tax Law — Flutter App (Stage 2)

Firebase/FCM is intentionally excluded for this first build. The app uses:
- Flutter 3.x
- SQLite via sqflite
- HTTP manifest/download sync
- SharedPreferences for last sync timestamp
- Offline reader, bookmarks and notes
- Dynamic calculator rules read from `calculator_rules.payload_json`
- Local feedback storage (feedback is not uploaded in this build)

## API
Configured base URL:
`https://bdincometax.com/taxapp/api/v1/`

Expected:
- `GET manifest.php` with `success` and `modules`
- `GET download.php?module=...&since_version=...` with `success`, `version`, `records`

The download endpoint should return a full module snapshot whenever the requested version is older than the current module version. This is compatible with the provided Stage 1 schema, which does not retain per-record change history.

## Run
1. Install Flutter 3.x and Android Studio.
2. Extract this project.
3. Run `flutter pub get`.
4. Run `flutter run`.
5. Build: `flutter build appbundle --release`.

## Android internet permission
Add this line inside `android/app/src/main/AndroidManifest.xml` if it is not already present:
`<uses-permission android:name="android.permission.INTERNET"/>`

## Important scope notes
- No Firebase configuration, FCM, push notification handling, or remote feedback upload is included.
- Feedback is saved locally only. A future release should add a feedback sync queue.
- Sample tax rule is illustrative only. It is not a legally validated tax computation engine.
- Calculator currently applies the slab list and `min_tax_other` only. It does not implement location-based minimum tax, surcharge, investment rebate, tax credits, withholding adjustments, or all taxpayer categories.
- API sync downloads full snapshots when module version changes. Deleted rows are not purged in this initial version; a future server-side tombstone/snapshot replacement mechanism should address removals.
- The supplied sample seed data is test data and should not be treated as authoritative legal text or current tax rates.
