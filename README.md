# Taghra

A local-first grocery planner built with Flutter and Riverpod. Taghra helps households plan quantities and budgets, manage a pantry, and record shopping trips. The grocery workflow runs on-device, with optional Supabase account and household features.

## Run locally

Use Flutter 3.47.7 and an Android device or emulator.

```sh
flutter pub get --enforce-lockfile
flutter run
```

To test accounts, apply the SQL migrations from `supabase/migrations/` to a separate Supabase test project with synthetic data. Copy `env.example.json` to the ignored `env.json` and set the project URL and publishable key.

```sh
flutter run --dart-define-from-file=env.json
```

## Verify and build

```sh
flutter analyze
flutter test
flutter build apk --debug
```

The debug APK is for local testing. Run `supabase/tests/apply_and_test.sql` against a clean disposable PostgreSQL database to exercise the household and privacy policies.

## Architecture

```mermaid
flowchart LR
  UI["Flutter screens"] --> State["Riverpod"]
  State --> Domain["Quantity, budget and pantry rules"]
  State --> Journal["Journaled local storage"]
  Journal --> Device["Guest and account workspaces"]
  State --> Repository["Account and household repositories"]
  Repository --> Cloud["Supabase Auth and PostgreSQL"]
  Cloud --> RLS["Household and privacy policies"]
```

[Fonts and icon licenses](assets/licenses/)
