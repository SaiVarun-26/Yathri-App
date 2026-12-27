# FlowAtlas
### Smart Travel Diary & Mobility Intelligence Platform

> **Automatic travel diary for citizens. Anonymous mobility insights for governments.**
>
> Developed for **Smart India Hackathon (SIH 2025)** – Problem Statement **SIH25082**

---

# 📖 Overview

FlowAtlas is an AI-powered mobility intelligence platform that anonymously captures travel behaviour to help governments make data-driven infrastructure decisions while preserving citizen privacy.

It has two parts:

- **FlowAtlas**, the citizen app: a travel diary that detects, records and analyzes daily journeys without any manual input
- **FlowAtlas Government Portal**, a web dashboard: anonymous mobility analytics for transport planners

The citizen app provides users with personalized travel insights, fuel consumption estimates, travel history, eco scores and commute analytics while, with explicit user consent, anonymously sharing aggregated mobility patterns with government agencies for infrastructure planning.

The project is designed with a **Privacy First** approach where precise user location never leaves the device.

---

# ✨ Features

## 👤 Your Account

- Continue with Google: one tap, no password to make up
- Stays signed in, and the diary comes back on a new phone (without routes, which never leave the old one)
- Use without an account, and sign in later without losing anything
- See what is stored about you, download it, sign out or delete the account, all in Settings

---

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

FlowAtlas estimates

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

A separate web portal gives planners anonymous mobility analytics, live from the Realtime Database. One dashboard serves every government: the signed-in account decides which region's map and trips it opens. Tamil Nadu and Sri Lanka are set up today.

- **Accounts**: officers sign in with Firebase. Their account decides the region, the pages they see and whether they may publish notices
- **Live or sample data**: one switch in the title bar, with a chip that shows whether the live feed is connected
- **Home**: a map of today's traffic, with a summary beside it: trips and distance, district coverage, congestion index, average speed, distance and duration, peak hour, most used transport, most congested district and CO₂, with most compared with the same finished hours of yesterday, and the last 7 days with the 7 before
- **Map**: a density heatmap of the whole region, or its areas coloured by trips or congestion. Hover an area for today's trips, congestion, average speed, peak hour and trend; click it to zoom in one level, down to a 1 km heatmap. The panel beside the map can be hidden
- **Time slider**: play or scrub through the hours of the day and watch the traffic change
- **Analytics**: trips, distance, duration, mode split, peak hours, a calendar of trips per day, weekdays against weekends, the busiest districts through the day, monthly trend and a district comparison to search and sort, with CSV and PDF export
- **Filters**: morning, afternoon, evening, night, weekday, weekend and any date range
- Origin–destination flows, shown as a table and never as routes
- Public transport demand and planning recommendations
- Public advisories, sent to citizens in the region

| Region | Levels | Borders |
|---|---|---|
| Tamil Nadu | State, 38 districts, 1 km heatmap | [INDIAN-SHAPEFILES](https://github.com/datta07/INDIAN-SHAPEFILES), MIT |
| Sri Lanka | Country, 9 provinces, 25 districts, 1 km heatmap | [Natural Earth](https://www.naturalearthdata.com), public domain; towns from [GeoNames](https://www.geonames.org), CC BY 4.0 |

Borders are simplified to about 400 m, so they are fine for a regional view but not a legal boundary. To use a department's own file, see [Adding a government region](#-government-regions).

Congestion compares each road trip with the clear-road speed (85th percentile) of trips by the same mode and of similar length. A congestion index of 40 means trips take 40% longer than on a clear road.

The heatmap spreads each place's trips smoothly into the places around it. It never draws a single trip: it counts squares of 10 km for a whole region, 5 km for a province and 1 km for a district, and leaves out any square with fewer than 5 trips.

No personally identifiable information is visible.

### Design

The portal's look is set in one file, `lib/features/government/presentation/portal_theme.dart`. The citizen app has its own theme.

- **Colour**: white panels on `#F6F7F9`, lines in `#E5E7EB`, text in `#111827` and `#6B7280`, and one accent, `#2563EB`. Green, yellow, orange and red are kept for traffic
- **Type**: [Inter](https://rsms.me/inter/) in three weights, in `assets/fonts/inter` under the SIL Open Font License, so no font is downloaded from another company
- **Spacing**: steps of 8 px, with 4 inside controls
- **Motion**: 160 ms on hover, 240 ms between pages, 600 ms for figures and charts. All of it is off if the officer's device asks for less motion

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
│   └── utils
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

## Citizen app design

Everything the app is drawn from is in `lib/core/theme` and `lib/core/widgets`.

- **Colour**: white panels on `#F6F7F5` with a thin line around them, and one accent, a deep green. Gold marks where a trip starts, and red is only for deleting
- **Type**: Inter, the same bundled font as the portal, with figures of equal width so numbers line up
- **Shape**: no shadows and no gradients. Lists share one panel with lines between the rows, instead of a card for each
- **Spacing and motion**: `Gaps` and `Motion` hold the only values used. Movement stops when the phone asks for less
- **Every page** has a loading and an empty state, and is tested at five sizes from a small phone to a tablet, with text up to twice as large

Pages rebuild only when a value they show has changed. Tabs are built when first opened, the diary builds a day at a time, and a hidden tab listens to nothing.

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

- Firebase Authentication, with Google Sign-In for citizens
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

Sign in with a government account (see [Firebase Setup](#-firebase-setup)). There is no other way in, and nothing about any account is built into the portal.

The header shows the officer, government, region, country, role and environment. A development build says **Development** and a release build **Production**. For a test site, build with `--dart-define=YATHRI_ENVIRONMENT=staging`.

### Live and sample data

The switch at the top right chooses where every figure, chart and map comes from:

- **Live Data** reads `regions/{id}/trips` in the Realtime Database and listens for more. A trip a phone shares appears on the open page within about three seconds, without a refresh. Nothing is made up: with no trips, the dashboard says so.
- **Sample Data** uses generated trips for the officer's own region, is labelled on screen and in exported files, and reads nothing from Firebase.

The two are never mixed. Each has its own providers in `admin_providers.dart`, and switching drops the other's figures and closes its listeners.

A development build opens on sample data and a release build on live data. To choose, add this to the run or build command:

```bash
--dart-define=YATHRI_PORTAL_DATA=live     # or sample
```

The chip beside the switch follows the database's own connection state:

| Chip | Meaning |
|---|---|
| Connected to Live Data | Trips are arriving as phones send them |
| Waiting for first trip… | Connected, but this region has never received a trip |
| Connecting… | Not connected yet. Becomes offline after 8 seconds |
| Firebase Offline | No connection. The last figures stay, and the rest catch up once it is back |
| Live Data Refused | The database rules turned the account down. Deploy the rules, and check the account's profile |

### Check that phones are getting through

1. Open the dashboard on **Live Data**.
2. On a phone, turn on anonymous sharing, then complete a journey that starts in the region.
3. **Latest incoming trip** on the Home page shows it, with the same mode, distance and duration as the phone's Privacy page.

The first trips appear only there. Figures, charts and the map show a group once it has 5 trips, to protect privacy.

## Check your changes

```bash
flutter analyze
flutter test
```

To test the database security rules, and the admin tools:

```bash
cd tool/rules
npm install
npm test

cd ../admin
npm test
npm run test:login
```

The last one signs in for real, against Firebase's Auth emulator on your computer, and checks what each account may read. It needs no Firebase project.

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

Or on Vercel, which builds it by itself. The portal is live at **https://flowatlas-ten.vercel.app**.

```bash
npx vercel --prod
```

The first run asks you to sign in and to name the project. Keep the settings it finds. `vercel.json` and `tool/vercel/build.sh` tell Vercel how to build, with the Flutter version set in the script, and `.vercelignore` limits what is uploaded to the portal's own code. If the project is connected to GitHub instead, set the branch to release from under **Settings > Environments > Production**. Previews of other branches are marked **Staging** in the header.

Vercel Web Analytics counts visits to the portal. It sets no cookies and receives no trips and no account details. The citizen app has no analytics.

Only officers can get past the sign-in page, but anyone can open it, so deploy the [database rules](#-firebase-setup) first.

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

1. Enable, under **Authentication > Sign-in method** and **Realtime Database**

- Google: how citizens sign in
- Anonymous: people who use the app without an account, and the connection that anonymous summaries are sent on
- Email & Password: government officers
- Firebase Realtime Database

Google sign-in also needs to know the app's signing keys:

- In **Project settings > Your apps > Android**, add the SHA-1 and SHA-256 of every key the app is signed with. `cd android && ./gradlew signingReport` prints those on your computer. For the Play Store, also add the **App signing key** and **Upload key** from Play Console, under **App integrity**
- Download `google-services.json` again and replace `android/app/google-services.json`. Its `oauth_client` list must not be empty. Until then the app says "Google sign-in is not available on this phone right now"
- In Google Cloud, under **Google Auth Platform**, fill in the app's name, support email and privacy policy, and publish it. The app asks only for name, email and picture

2. Deploy the security rules

```bash
firebase deploy --only database
```

The rules accept only rounded, anonymous summaries, filed under a region. App builds older than these rules cannot share trips until they are updated. Until they are deployed, people can sign in but their profile cannot be saved. The app tries again each time it opens.

3. Create government accounts

```bash
cd tool/admin
npm install
export GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json
node officers.mjs add s.kumar@tn.example.gov.in --name "S. Kumar" --government "Tamil Nadu Transport Authority" --country "India" --region "Tamil Nadu"
node officers.mjs add n.perera@example.gov.lk --name "N. Perera" --government "Sri Lanka Transport Authority" --country "Sri Lanka" --region "National"
```

In Windows PowerShell, set the variable with `$env:GOOGLE_APPLICATION_CREDENTIALS="C:\path\to\service-account.json"`. The key comes from **Project settings > Service accounts**. Never commit it.

For a new account the tool prints a link where the officer chooses a password, so nobody else ever knows it. Run it again to change an officer's region or permissions. `remove <email>` takes the access away and `list` shows every government account.

If the address already has an account that is not a government one, the tool stops: whoever signed up with it could still get in. Add `--replace` to delete that account and make a new one. This is also how to bring back an officer you removed.

Officers can read the dashboard, the analysis pages and the map. Add `--can-publish` for one who may also publish public notices.

Accounts from earlier versions, with an `admin` claim or the role `government_admin`, open nothing until they are added this way.

For a demonstration, `node seed-demo.mjs` creates the accounts in `demo-accounts.json`. Set `DEMO_PASSWORD` to choose their password, or each gets a random one, printed once. They read the same trips as real officers, so remove them with `node seed-demo.mjs --remove` before real trips arrive.

4. Move earlier trips (only if the project has any at `gov/trips`)

```bash
node move-trips.mjs https://<project>.firebasedatabase.app
```

This counts the trips that belong to each region. Add `--apply` to move them.

5. Partner offers (optional)

The Rewards tab lists offers found at `offers/{id}`, each with `title`, `partner` and `level` (the level needed to use it). Add them in the Firebase console.

---

# 🌍 Government Regions

One dashboard, one codebase, any number of governments. Everything that differs between them is in a **region config** and a **GeoJSON file**.

## Role-based access

An officer's profile is stored as Firebase custom claims, which only the project's administrator can write, with `tool/admin/officers.mjs`:

```json
{
  "role": "government",
  "country": "India",
  "region": "Tamil Nadu",
  "displayName": "Tamil Nadu Transport Authority",
  "permissions": ["dashboard.read", "analytics.read", "heatmap.read"]
}
```

A government that covers a whole country has the region `National`. The officer's own name is the account's display name.

It is not kept at `users/{uid}`, because every account can write there: that is where a citizen's private backup goes. Someone could have made themselves an officer.

**Signing in**

1. Firebase Authentication checks the email and password.
2. The portal fetches a new token and reads the profile from it.
3. The role must be `government`, with a country, a region and `dashboard.read`.
4. The country and region give the region's config, map and data path, and its dashboard opens.

An account without the role or the permission, or for a place that is not set up, gets a page that says so. If the profile changes while the portal is open, the portal follows it when Firebase next renews the sign-in, within an hour.

**Signing out** first takes the dashboard down, with its listeners, its providers and every trip in memory, then ends the Firebase session and returns to the sign-in page.

| Permission | Allows | Checked by |
|---|---|---|
| `dashboard.read` | Opening the portal and reading the region's trips | Database rules and portal |
| `analytics.read` | Analytics, Flows, Transit, Actions and exports | Portal |
| `heatmap.read` | Map | Portal |
| `advisories.write` | Publishing and withdrawing public notices | Database rules and portal |

The middle two choose which pages an officer sees. They do not hide any data, since every page is drawn from the same trips.

| Country and region | Region id |
|---|---|
| Sri Lanka, National | `sri-lanka` |
| India, Tamil Nadu | `india_tamil-nadu` |

The id is the country and region in lower case, with spaces as hyphens. `National` adds nothing. The portal (`RegionConfig.idFor`), the database rules and the admin tools all work it out the same way.

## Region configuration

No page asks which region it is showing. Each file in `lib/features/government/regions/` describes one region:

| Field | Purpose |
|---|---|
| `country`, `region` | Matched against the account's profile. `RegionConfig.national` for a whole country |
| `geoJson` | The region's map in `assets/regions/`: boundaries, areas, towns, labels and label points |
| `levels` | The geography from largest to smallest, such as province then district. Each click on the map goes one level down |
| `bounds`, `defaultZoom` | What the map frames, and where it starts |
| `clock` | Time zone, so "8 am" is 8 am there. Whole and half hours from UTC are supported |
| `locale` | How numbers are written: 1,23,456 or 123,456 |
| `units` | Kilometres or miles, for every distance, speed and export |
| `currency` | Shown in the account menu. No figure on the dashboard is an amount of money |
| `advisoryExample` | The hint in the advisory form |

The Firebase data path, `regions/{id}`, follows from the country and region. The dashboard's text is in English.

## Adding a government region

1. Get a GeoJSON file of the region's smallest areas, such as districts, with a licence that allows it.
2. Describe it in `tool/regions/specs/{id}.json`: which property of the file holds each level's name, and the main towns. Copy one of the two that are there.
3. Build the map:

```bash
cd tool/regions
node build.mjs specs/{id}.json districts.geojson ../../assets/regions/{id}.geojson
```

4. Add `lib/features/government/regions/{name}.dart` with its `RegionConfig`, and list it in `regions.dart`.
5. Run `flutter test`. `region_test.dart` checks every listed region: borders, labels, levels, towns and that it does not overlap another.
6. Release the citizen app and the portal, then give the government's accounts their claims.

No page, chart or database rule changes. The citizen app needs the release because each phone works out which region a trip belongs to.

## Firebase structure

```
regions/
  india_tamil-nadu/
    trips/{random id}     anonymous summaries
    alerts/{id}           public advisories
  sri-lanka/
    trips/{random id}
    alerts/{id}
users/{uid}/
  profile                 name, email, picture, country, consent and two dates
  trips/{id}              private backup
                          both readable only by their owner
offers/{id}               partner offers
```

A trip goes to one government only: the region it started in or, if it started outside every region, the one it ended in. The phone works this out from the same 1 km areas it already sends, so nothing more is collected. Trips outside every region are not sent.

## Security model

**Citizens**

- Android shows the account chooser, Google gives the app a signed proof, and Firebase checks it. The app never sees a password
- The phone keeps the session, so nobody is asked twice. It is checked with the server when the app opens, at most once an hour. If it was withdrawn or the account was blocked, the app goes to the welcome page and says why. Trips on the phone stay. Being offline ends nothing
- `users/{uid}/profile` can be read and written only by its owner, and the email in it must be the one Firebase has verified. An anonymous session cannot have a profile
- Anonymous summaries are sent on a second connection with an anonymous session of its own (`AnonymousLink`), so the server never sees one arrive from a named account
- Someone who used the app without an account and then signs in keeps the same account number, and so their backup. If that Google account already has a diary, the two are joined and the temporary session is deleted
- If the phone holds another person's trips, the app asks before replacing them

**Officers**

- **Database rules** decide what can be read. `regions/{id}/trips` opens only to the role `government` with `dashboard.read`, and only if the account's country and region give exactly that id. Publishing a notice needs `advisories.write` as well. No account can read `regions/` as a whole, and a national account cannot read a state's data.
- **The portal** asks only for its own region's path, ignores any record that neither starts nor ends in the region, and keeps each account in a separate scope, so nothing carries over from one sign-in to the next.
- **Advisories** can be posted and withdrawn only by the region's own accounts. They are public, so any phone can read them. Each phone reads every region's and shows those for where it is, so the server is never told where that is.
- **Taking access away** ends the sign-in. A page that is already open can keep reading for up to an hour, until its token runs out.
- `tool/rules/test.js` checks these cases, including every attempt by one government to reach another's data.

What the rules cannot check is whether a trip really happened. Any installed app may add summaries, so someone who takes the app apart could send made-up ones. Firebase App Check is the protection against that and is not set up yet.

A government that may not store data outside its own country needs its own Firebase project. Build the app and portal for it with its own `lib/firebase_options.dart`.

---

# 🔒 Privacy Model

## Stored only on device

- Exact route
- GPS coordinates
- Names given to places
- Vehicle details

These are also left out of Android's backup.

## Stored in user's cloud account

For someone who signs in with Google, a profile: account number, name, email address, link to the Google picture, country, whether they share anonymous summaries, and the dates of the first and latest sign-in. Someone without an account has no profile.

A private copy of each trip, under the account number:

- Origin and destination zone (about 1 km)
- Start and end time, and when the copy was last changed
- Distance, time spent moving, top speed and cost
- Transport mode, how sure the app was of it, and whether the user corrected it
- Whether the trip was shared

No other user and no officer can read it. Whoever administers the Firebase project can open it in the console, so that project should be run by the FlowAtlas team and not by the department that receives the summaries.

## Shared with Government (Only with Consent)

With the government of the region the trip was in, and no other:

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

The Government Portal hides any analytics group with fewer than **5 trips** to preserve anonymity. Each summary is stored under a random ID and is sent on a connection that is not signed in as the person, so summaries cannot be linked to a person or to each other.

One place shows a single trip: **Latest incoming trip**, there to check that phones are getting through. It has only the fields above, with areas by name and never as coordinates, and no history or export. It also shows when the open page received the trip, to the minute. That time is not sent by the phone or stored, so it is lost when the page closes.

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

# 🏷 The earlier name

FlowAtlas used to be called Yathri. A few names that nobody sees keep the old spelling, because changing them would break something:

| Name | Why it stays |
|---|---|
| Firebase project `yathri-cf207`, `firebase_options.dart`, `google-services.json`, `.firebaserc` | The app's data and accounts live there. A project's ID cannot be changed |
| Android app ID and namespace `in.yathri.yathri` | Under another ID, Android and the Play Store would treat it as a different app, and Firebase would refuse it |
| Dart package `yathri` | Used in every `package:` import, and never shown |
| Build flags `YATHRI_ENVIRONMENT`, `YATHRI_PORTAL_DATA`, `YATHRI_TILE_URL` | Existing build commands keep working |
| `yathri_trips.json` on the phone | It is the user's diary. An update has to find it |
| Notification channels `yathri_trip_detection`, `yathri_commute` | Android keeps each person's sound and mute choices under these IDs |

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
