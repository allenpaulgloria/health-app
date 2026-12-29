# Big Boy

An **offline-first** Flutter Android health tracking app (*Made by Big Boy*) that consolidates **Food & Macro Tracking**, **Intermittent Fasting**, a **Named-Exercise Interval Timer**, and **Weight Tracking** into a single local SQLite database with **Google Drive & Local JSON Backup**.

## Features

- **Today Dashboard:** Unified daily overview of Calories & Macros, active Fasting status, latest Weight & 7-day delta, and quick-launch Interval Workouts.
- **Hybrid Food & Macro Tracker (Calories, Protein, Carbs, Fat):**
  - Pre-seeded offline SQLite catalog (USDA whole-food staples + common Filipino/Asian dishes) with Favorites & Recent items.
  - Optional **Gemini AI** (`gemini-helium`) meal text, meal photo, and Nutrition Facts label photo estimator (API key stored encrypted on-device, never uploaded to Drive backups).
  - Optional **Open Food Facts** barcode scanner (free, no API key) with automatic local offline caching.
  - Custom food creation & editable daily meal logs (Breakfast, Lunch, Dinner, Snacks).
- **Intermittent Fasting Tracker:** Live circular timer, protocol presets (`16:8`, `18:6`, `20:4`, `OMAD`, `24h`, custom), retroactive start/end editing, streaks, and complete raw history.
- **Named-Exercise Interval Timer:**
  - Build ordered named-exercise workouts with **Prep Time**, per-exercise **Work/Rest**, drag-to-reorder sequence, **Rounds**, and **Cooldown**.
  - Full-screen color-coded workout player with bundled countdown beeps, phase chimes, optional **TTS voice announcements**, wake lock, and automatic workout history logging.
- **Weight Tracker:** Quick weigh-ins (`kg` / `lbs`), interactive actual vs. 7-day moving average chart with goal line, and full editable weigh-in history.
- **Google Drive & Local Backup:**
  - Stores all raw data as portable JSON snapshots in a visible **`HealthTracker Backups`** folder in your Google Drive (`drive.file` scope) with 1-tap backup, snapshot restore (with pre-restore local safety copy), and optional daily Wi-Fi auto-backup.
  - Includes 100% offline **Export JSON / Import JSON** local backup.
- **Material 3 Theme:** Follows system theme by default with Light / Dark / System toggle.

## Setup Notes

### AI Nutrition Estimator (Optional)
1. Get a Gemini API key from Google AI Studio.
2. Open **Settings & Backup -> AI Nutrition Assistant** inside the app and paste your key (stored encrypted on-device via `flutter_secure_storage`).

### Google Drive Backup (Android OAuth Setup)
To enable Google Sign-In for Google Drive backups in your own release/debug builds:
1. Create a project in Google Cloud Console and enable the **Google Drive API**.
2. Configure the OAuth Consent Screen and add the `https://www.googleapis.com/auth/drive.file` scope.
3. Create an **Android OAuth 2.0 Client ID** with package name `com.allen.healthapp.health_app` and your keystore SHA-1 fingerprint.

## Development

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```
