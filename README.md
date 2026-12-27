# 🚀 Yathri
### Smart Travel Diary & Mobility Intelligence Platform

> **Automatic travel diary for citizens. Anonymous mobility insights for governments.**
>
> Developed for **Smart India Hackathon (SIH 2025)** – Problem Statement **SIH25082**

---

# 📖 Overview

Yathri is an intelligent travel diary that automatically detects, records and analyzes a user's daily journeys without requiring manual input.

The application provides users with personalized travel insights, fuel consumption estimates, travel history, eco scores and commute analytics while, with explicit user consent, anonymously sharing aggregated mobility patterns with government agencies for infrastructure planning.

The project is designed with a **Privacy First** approach where precise user location never leaves the device.

---

# ✨ Features

## 🚶 Automatic Trip Detection

- Automatic trip start & stop detection
- Background tracking
- Live GPS tracking
- Automatic route generation
- No manual interaction required

---

## 🚗 Transport Mode Detection

Automatically detects

- Walking
- Running
- Bicycle
- Motorcycle / Scooter
- Car
- Auto
- Bus
- Train

Uses multiple movement characteristics including

- Average speed
- Maximum speed
- Speed consistency
- Stop frequency
- Acceleration
- Braking
- Heading changes
- Distance travelled
- Trip duration

Low confidence predictions are displayed as

> Probably Bike

instead of showing incorrect classifications.

Users can manually correct transport modes to improve future predictions.

---

## 📒 Smart Travel Diary

Automatically records

- Start time
- End time
- Distance
- Duration
- Route preview
- Transport mode
- Estimated fuel cost

Trips are organized by day and can be viewed later.

---

## 📊 Personal Insights

Automatically generates

- Daily summary
- Weekly summary
- Monthly summary
- Yearly summary

Analytics include

- Total distance
- Total trips
- Total travel time
- Fuel expenditure
- Favourite transport
- Favourite places
- Most active day
- Most active hour
- Average commute
- Carbon footprint
- Eco score

---

## ⛽ Fuel Tracking

Users can configure

- Vehicle type
- Mileage (km/L)
- Fuel price

Yathri estimates

- Fuel consumed
- Trip cost
- Daily fuel expense
- Weekly fuel expense
- Monthly fuel expense
- Lifetime fuel expense

---

## 🏆 Rewards

- XP based progression
- Travel levels
- Achievements
- Monthly challenges
- Green streaks
- Eco goals

---

## 🔒 Privacy Dashboard

Users can see

- What data is stored
- What data is shared
- Upload history
- Privacy score
- Download personal data
- Delete personal data
- Enable/disable anonymous government sharing

---

## 🏛 Government Mobility Portal

A separate web portal gives planners anonymous mobility analytics for Tamil Nadu, live from the Realtime Database.

- **Home**: today's trips, district coverage, congestion index, average speed and duration, peak hour, most congested district and CO₂, with most compared with the same finished hours of yesterday
- **Tamil Nadu map**: all 38 districts, coloured by trips or congestion. Hover a district for its figures; click it to zoom in to a 1 km heatmap
- **Time slider**: play or scrub through the hours of the day and watch the traffic change
- **Analytics**: trips, distance, duration, mode split, peak hours, weekdays against weekends, monthly trend and a sortable district comparison, with CSV and PDF export
- **Filters**: morning, afternoon, evening, night, weekday, weekend and any date range
- Origin–destination flows, shown as a table and never as routes
- Public transport demand and planning recommendations
- Public advisories, sent to every citizen's app

District borders come from an open dataset and are simplified to about 400 m, so they are fine for a statewide view but not a legal boundary. To use the department's own file, see `tool/districts/build.mjs`.

Congestion compares each road trip with the clear-road speed (85th percentile) of trips by the same mode and of similar length. A congestion index of 40 means trips take 40% longer than on a clear road.

No personally identifiable information is visible.

---

# 🏗 Architecture

The application follows **Clean Architecture** with feature-first organization.

```
lib/
│
├── core/
│   ├── theme
│   ├── widgets
│   ├── geo
│   ├── firebase
│   └── utilities
│
├── features/
│   ├── auth
│   ├── trips
│   ├── diary
│   ├── analytics
│   ├── rewards
│   ├── milestones
│   ├── reminders
│   ├── transparency
│   ├── fuel
│   ├── places
│   ├── reports
│   ├── alerts
│   ├── settings
│   └── government
```

Each feature contains

```
Domain
Data
Services
Providers
Presentation
```

---

# 🛠 Tech Stack

## Mobile

- Flutter
- Dart
- Material 3

## State Management

- Riverpod

## Architecture

- Clean Architecture
- Repository Pattern
- Feature-first Architecture
- Dependency Injection

## Backend

- Firebase Authentication
- Firebase Realtime Database

## Maps

- flutter_map
- OpenStreetMap

## Location

- Geolocator

## Background Tracking

- flutter_foreground_task

## Local Storage

- JSON Storage
- path_provider

---

# 📱 Running the Project

## Install dependencies

```bash
flutter pub get
```

## Run Citizen Application

```bash
flutter run
```

## Run Government Portal

```bash
flutter run -d chrome -t lib/admin_main.dart
```

Sign in with an officer account (see [Firebase Setup](#-firebase-setup)) to see live trips, or choose sample data to explore. Sample data is always labelled.

## Check your changes

```bash
flutter analyze
flutter test
```

To test the database security rules:

```bash
cd tool/rules
npm install
npm test
```

## Build a release

Citizen app:

```bash
flutter build appbundle
```

For the Play Store, first create `android/key.properties` with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`. Without it, release builds use the debug key and only suit testing. The file is ignored by git.

Government portal:

```bash
flutter build web -t lib/admin_main.dart
firebase deploy --only hosting
```

## Map tiles

Maps use OpenStreetMap's public tile server, which is meant for light use. For a public launch, choose a tile provider and add this to the run and build commands:

```bash
--dart-define=YATHRI_TILE_URL="https://tiles.example.com/{z}/{x}/{y}.png"
```

---

# 🔥 Firebase Setup

`lib/firebase_options.dart` already points at this project's Android app and web portal. Only to use a different Firebase project, install the FlutterFire CLI and generate the file again. The portal needs the web entry:

```bash
dart pub global activate flutterfire_cli
flutterfire configure --platforms=android,web
```

1. Enable

- Anonymous Authentication
- Email & Password Authentication
- Firebase Realtime Database

2. Deploy the security rules

```bash
firebase deploy --only database
```

The rules accept only rounded, anonymous summaries. App builds older than these rules cannot share trips until they are updated.

3. Create an administrator account

Add the officer under **Authentication > Users** in the Firebase console, then give the account access:

```bash
cd tool/admin
npm install
GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json node set-admin.mjs officer@example.gov.in
```

In Windows PowerShell, set the variable first: `$env:GOOGLE_APPLICATION_CREDENTIALS="C:\path\to\service-account.json"`. Add `--remove` to take access away. Never commit the service account key.

4. Partner offers (optional)

The Rewards tab lists offers found at `offers/{id}`, each with `title`, `partner` and `level` (the level needed to use it). Add them in the Firebase console.

---

# 🔒 Privacy Model

## Stored only on device

- Exact route
- GPS coordinates
- Names given to places
- Vehicle details

These are also left out of Android's backup.

## Stored in user's cloud account

A private copy of each trip, under a random account number:

- Origin and destination zone (about 1 km)
- Start and end time, and when the copy was last changed
- Distance, time spent moving, top speed and cost
- Transport mode, how sure the app was of it, and whether the user corrected it
- Whether the trip was shared

No other user and no officer can read it. Whoever administers the Firebase project can open it in the console, so that project should be run by the Yathri team and not by the department that receives the summaries.

## Shared with Government (Only with Consent)

- Origin zone
- Destination zone
- Mode
- Distance, rounded to 0.5 km
- Duration, rounded to 5 minutes
- Date and hour of travel

Never shared

- Name
- Phone number
- Email
- User ID
- Exact coordinates
- Route

The Government Portal hides any analytics group with fewer than **5 trips** to preserve anonymity. Each summary is stored under a random ID, so summaries cannot be linked to a person or to each other.

To draw maps and name places, the app contacts OpenStreetMap and the phone's own map service, which see the neighbourhood being looked up.

---

# 🚘 Transport Mode Detection

The transport classifier uses multiple movement characteristics rather than relying only on speed.

Features include

- Average speed
- Top speed
- Speed consistency
- Stops per kilometre
- Time spent stationary
- Acceleration
- Braking
- Heading changes

User corrections are stored locally and reused to improve predictions for similar future trips.

---

# 📈 Future Improvements

- Machine Learning based transport classification
- Real-time traffic prediction
- Route recommendation
- Crowd density estimation
- Public transport integration
- Weather-aware travel insights
- Multi-device synchronization
- Offline map support

---

# 🎯 Smart India Hackathon

**Problem Statement**

**SIH25082**

Theme

**Smart Mobility & Urban Infrastructure**

---

# 👥 Team

**TechTactix**

---

# 📄 License

This project was developed as part of the **Smart India Hackathon (SIH)** and is intended for academic and demonstration purposes.
