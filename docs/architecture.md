# How the code is organised

[Back to the README](../README.md)

## Folders

The app and the portal share one Flutter project. Code is grouped by feature, and each feature is split into the same layers.

```
lib/
├── main.dart            starts the citizen app
├── admin_main.dart      starts the Government portal
├── core/
│   ├── theme            colours, type, spacing and motion
│   ├── widgets          panels, rows and other shared pieces
│   ├── geo              distances and map tiles
│   ├── firebase         start-up and the anonymous connection
│   └── utils
└── features/
    ├── auth             Google Sign-In, profile, sessions
    ├── onboarding       consent and first-time setup
    ├── home
    ├── trips            detection, mode, live trip, storage and backup
    ├── diary
    ├── analytics        insights
    ├── reports          monthly and yearly report
    ├── fuel             vehicle, fuel cost
    ├── places           names given to places
    ├── rewards          levels, challenges, offers
    ├── milestones
    ├── reminders        usual commute
    ├── alerts           government notices
    ├── transparency     the Privacy page and its log
    ├── settings
    └── government       the portal, and the anonymous summary the app sends
```

| Layer | Holds |
|---|---|
| `domain` | Plain Dart: what a trip, a region or a report is, and the sums |
| `data` | Reading and writing, on the phone and in Firebase |
| `services` | Work that runs by itself, such as detection and sharing |
| `providers` | Riverpod providers that join the layers together |
| `presentation` | Pages and widgets |

A feature has only the layers it needs.

Outside `lib`:

| Folder | Holds |
|---|---|
| `assets/regions` | One map file for each region |
| `database.rules.json` | Who may read and write what in the database |
| `test` | Tests for the app, the portal and the path between them |
| `tool/admin` | Creates and removes officers' accounts |
| `tool/regions` | Builds a region's map file |
| `tool/rules` | Tests for the database rules |
| `tool/vercel` | The build script Vercel runs |

## What is kept where

Trips are saved as JSON on the phone first, so the diary works offline. A signed-in person's trips are also backed up to their own part of the database, without routes. Anonymous summaries go to the region's part on a separate connection. [Firebase structure](regions.md#firebase-structure) shows the layout.

## The earlier name

FlowAtlas used to be called Yathri. A few names that nobody sees keep the old spelling, because changing them would break something:

| Name | Why it stays |
|---|---|
| Firebase project `yathri-cf207`, `firebase_options.dart`, `google-services.json`, `.firebaserc` | The app's data and accounts live there. A project's ID cannot be changed |
| Android app ID and namespace `in.yathri.yathri` | Under another ID, Android and the Play Store would treat it as a different app, and Firebase would refuse it |
| Dart package `yathri` | Used in every `package:` import, and never shown |
| Build flags `YATHRI_ENVIRONMENT`, `YATHRI_PORTAL_DATA`, `YATHRI_TILE_URL` | Existing build commands keep working |
| `yathri_trips.json` on the phone | It is the user's diary. An update has to find it |
| Notification channels `yathri_trip_detection`, `yathri_commute` | Android keeps each person's sound and mute choices under these IDs |
