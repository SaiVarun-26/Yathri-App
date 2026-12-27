<img src="docs/images/icon.png" alt="FlowAtlas logo" width="80">

# FlowAtlas

**A travel diary that fills itself in, and anonymous travel data for the people who plan our roads.**

Live portal: **https://flowatlas-live.vercel.app** (officers' sign-in)

Built by Team TechTactix for Smart India Hackathon 2025, problem statement SIH25082.

![The portal's home page, a map of Tamil Nadu with the busiest areas in colour and the day's figures beside it](docs/images/portal-tamil-nadu.jpg)
<sub>The Government portal showing Tamil Nadu. All the pictures on this page use sample data.</sub>

## Why we built it

To plan a bus route or a flyover, a government has to know how people travel. Most of the time it finds out by asking them, door to door, with a form. For its current city plan, Chennai's transport authority [set out to visit about 50,000 homes](https://www.dtnext.in/news/chennai/cumta-to-survey-households-to-identify-exact-travel-preferences-719115). Surveys like that are slow and costly, so they are repeated only once in several years, and in between everyone works with old figures.

Phones already know when we move. FlowAtlas uses that to give planners the same basic answers all year round: where trips start and end, at what hour, and by which mode of travel. It does this without telling them who made the trip.

It is not a navigation app, a cab app or a way to track anybody.

## What it is

There are two parts, built from the same code.

| | For | What it does |
|---|---|---|
| **Citizen app** (Android) | Anyone | Notices each trip, works out how you travelled and keeps a private diary with costs and insights |
| **Government portal** (web) | Transport officers | Shows the anonymous totals for their own region on maps and charts |

### The app

![Three app screens: the home page with today's distance, a trip being recorded on a map, and the finished trip](docs/images/app-trip.jpg)

Once trip detection is on, there is nothing to start or stop. The app sees that you have set off, records the trip and closes it when you have stayed put for a few minutes. It then suggests the mode: walking, running, cycle, bike or scooter, car, auto, taxi, bus, metro or train. When it isn't sure, it says so ("Probably Bus"), and a correction from you helps it with similar trips later.

![Three app screens: the travel diary, monthly insights and rewards](docs/images/app-diary-insights-rewards.jpg)

The rest is there to make the app worth keeping: a searchable diary, fuel and fare costs, weekly and monthly insights, a report you can share as a picture, a reminder about your usual commute, and points for greener travel. You can sign in with Google to get your diary back on a new phone, or use it without an account. More in [the citizen app](docs/citizen-app.md).

### The portal

![A single district opened on the map, with a slider for the hour of the day](docs/images/portal-district.jpg)

- A map of where trips start and end. Click a district to go down to 1 km squares, and drag the slider to see the day hour by hour
- Congestion, average speed, peak hours and the share of each mode, compared with earlier days
- Movement between districts, demand for public transport and a list of places to look at first
- Notices, such as a road closure, that reach people in the region
- Export to CSV and PDF

One portal serves every government. The officer's account decides which region opens, and the database refuses to hand over any other. Tamil Nadu and Sri Lanka are set up today, and [adding a region](docs/regions.md#adding-a-government-region) takes a map file and a short config.

Officers can switch between **Live Data**, sent by phones, and **Sample Data**, which we generated for demonstrations. The two are never mixed. More in [the Government portal](docs/portal.md).

## How a trip gets to the map

```mermaid
flowchart LR
  subgraph phone["On your phone"]
    trip["Trip found<br/>from GPS"] --> diary["Diary with the<br/>exact route"]
    trip --> cut["Short summary"]
  end
  cut -- "only if<br/>you agreed" --> db[("Database")]
  db -- "that region's<br/>officers only" --> portal["Portal"]
```

The phone makes the summary itself, before anything is sent. The database accepts only the fields listed below and rejects a record with anything extra in it.

## Privacy

This is the rule the whole project is built around: **the government never learns where a particular person travels.**

| Sent to the government, only if you agree | Never sent to the government |
|---|---|
| Start and end area, about 1 km across | Exact places or GPS points |
| Mode of travel | The route |
| Distance, rounded to 0.5 km | Name, email or phone number |
| Duration, rounded to 5 minutes | Any user or device ID |
| Date and hour | The exact time |

- Sharing is **off** until you turn it on, and you can turn it off again at any time
- The Privacy page lists what was shared from your phone and when. You can download or delete your data there
- If you sign in with Google, your name, email and a backup of your trips without their routes are kept in your own account. Officers cannot read any of it
- The portal's figures, charts and maps leave out any group of fewer than five trips. The one exception is a "latest trip" panel, there to check that phones are getting through. It shows the same few fields and keeps no history

<img src="docs/images/app-privacy.jpg" alt="The consent page shown when the app is first opened, and the Privacy page" width="480">

The full list, along with what we cannot protect against yet, is in [privacy and security](docs/privacy-and-security.md).

## How it guesses the mode of travel

A scooter and a cycle can go at the same speed, and so can a bus and a car, so speed alone is not enough. The app also looks at how often you stopped, how hard you sped up and braked, how much you turned and how steady the ride was. It compares all of that with a typical pattern for each mode, takes into account the vehicle you own and your past corrections, and picks the closest match.

These are rules we wrote and tuned by hand. There is no trained AI model in it, and it works from GPS alone.

## Built with

| Part | Uses |
|---|---|
| App and portal | Flutter, Dart, Riverpod |
| Accounts and data | Firebase Authentication, Firebase Realtime Database |
| Maps | flutter_map with OpenStreetMap |
| Trip detection | geolocator, flutter_foreground_task |
| Hosting | Vercel |

The code is grouped by feature under `lib/features`, with shared parts in `lib/core`. The app starts from `lib/main.dart` and the portal from `lib/admin_main.dart`. See [how the code is organised](docs/architecture.md).

## Run it yourself

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.47.5 or later, and an Android phone or emulator (Android 7 or later) for the app.

```bash
git clone https://github.com/SaiVarun-26/Yathri-App.git
cd Yathri-App
flutter pub get

flutter run                                      # the citizen app
flutter run -d chrome -t lib/admin_main.dart     # the portal
```

The portal opens on a sign-in page and needs an officer's account, which only the project's administrator can create. The [setup guide](docs/setup.md) covers that, along with Firebase, Google Sign-In, release builds and hosting.

Before sending a change:

```bash
flutter analyze
flutter test
```

## Where it stands

FlowAtlas is a working prototype. The portal is online. The app is not on the Play Store and has no users outside the team yet, so please read these before relying on it:

- How well it detects trips and modes has not been measured on a large group of people
- The map stays nearly empty until enough people in an area share their trips
- It can say that a 1 km square is congested, but not which street, because routes never leave the phone
- People who install an app like this may not travel the way everyone else does. We think it should first run alongside a normal survey and be compared with it
- Someone who takes the app apart could send made-up trips. Firebase App Check would guard against that and is not set up yet

Next on our list: a small pilot in one area, the phone's motion sensors as a second clue to the mode, maps that work offline, and links with public transport data. Further off: a trained model for the mode, keeping several phones in step, traffic and crowd forecasts, weather, and route suggestions.

## More to read

| Page | What is in it |
|---|---|
| [The citizen app](docs/citizen-app.md) | Every feature, and how detection works |
| [The Government portal](docs/portal.md) | Pages, live and sample data, how congestion is worked out |
| [Governments and regions](docs/regions.md) | Officer accounts, permissions, adding a region |
| [Privacy and security](docs/privacy-and-security.md) | What is stored where, and who can read it |
| [Setup guide](docs/setup.md) | Firebase, building, hosting, tests |
| [How the code is organised](docs/architecture.md) | Folders, and why some files still say "Yathri" |

## Credits

Made by **Team TechTactix**.

Map data © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors. Tamil Nadu's district borders come from [INDIAN-SHAPEFILES](https://github.com/datta07/INDIAN-SHAPEFILES) (MIT), Sri Lanka's from [Natural Earth](https://www.naturalearthdata.com), and its towns from [GeoNames](https://www.geonames.org) (CC BY 4.0). The typeface is [Inter](https://rsms.me/inter/) (SIL Open Font License).

This project was made for the Smart India Hackathon and is meant for academic and demonstration use.
