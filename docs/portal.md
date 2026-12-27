# The Government portal

[Back to the README](../README.md)

## What officers can see

A separate web portal gives planners anonymous mobility analytics, live from the Realtime Database. One dashboard serves every government: the signed-in account decides which region's map and trips it opens. Tamil Nadu and Sri Lanka are set up today.

- **Accounts**: officers sign in with Firebase. Their account decides the region, the pages they see and whether they may publish notices
- **Live or sample data**: one switch in the title bar, with a chip that shows whether the live feed is connected
- **Home**: a map of today's traffic, with a summary beside it: trips and distance, district coverage, congestion index, average speed, distance and duration, peak hour, most used transport, most congested district and CO₂, with most compared with the same finished hours of yesterday, and the last 7 days with the 7 before
- **Map**: a density heatmap of the whole region, or its areas coloured by trips or congestion. Hover an area for today's trips, congestion, average speed, peak hour and trend; click it to zoom in one level, down to a 1 km heatmap. The panel beside the map can be hidden
- **Time slider**: play or scrub through the hours of the day and watch the traffic change
- **Analytics**: trips, distance, duration, mode split, peak hours, a calendar of trips per day, weekdays against weekends, the busiest districts through the day, monthly trend and a district comparison to search and sort, with CSV and PDF export
- **Filters**: morning, afternoon, evening, night, weekday, weekend and any date range
- **Flows**: movement between areas, shown as a table and never as routes
- **Transit and Actions**: demand for public transport, and places to look at first
- **Advisories**: public notices for people in the region

![The Analytics page with trips by hour, the share of each mode and a calendar of trips per day](images/portal-analytics.jpg)
<sub>The Analytics page. Sample data.</sub>

| Region | Levels | Borders |
|---|---|---|
| Tamil Nadu | State, 38 districts, 1 km heatmap | [INDIAN-SHAPEFILES](https://github.com/datta07/INDIAN-SHAPEFILES), MIT |
| Sri Lanka | Country, 9 provinces, 25 districts, 1 km heatmap | [Natural Earth](https://www.naturalearthdata.com), public domain; towns from [GeoNames](https://www.geonames.org), CC BY 4.0 |

Borders are simplified to about 400 m, so they are fine for a regional view but not a legal boundary. To use a department's own file, see [Adding a government region](regions.md#adding-a-government-region).

Congestion compares each road trip with the clear-road speed (85th percentile) of trips by the same mode and of similar length. A congestion index of 40 means trips take 40% longer than on a clear road.

The heatmap spreads each place's trips smoothly into the places around it. It never draws a single trip: it counts squares of 10 km for a whole region, 5 km for a province and 1 km for a district, and leaves out any square with fewer than 5 trips.

No personally identifiable information is visible.

## Live and sample data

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

## Check that phones are getting through

1. Open the dashboard on **Live Data**.
2. On a phone, turn on anonymous sharing, then complete a journey that starts in the region.
3. **Latest incoming trip** on the Home page shows it, with the same mode, distance and duration as the phone's Privacy page.

The first trips appear only there. Figures, charts and the map show a group once it has 5 trips, to protect privacy.

## Design

The portal's look is set in one file, `lib/features/government/presentation/portal_theme.dart`. The citizen app has its own theme.

- **Colour**: white panels on `#F6F7F9`, lines in `#E5E7EB`, text in `#111827` and `#6B7280`, and one accent, `#2563EB`. Green, yellow, orange and red are kept for traffic
- **Type**: [Inter](https://rsms.me/inter/) in three weights, in `assets/fonts/inter` under the SIL Open Font License, so no font is downloaded from another company
- **Spacing**: steps of 8 px, with 4 inside controls
- **Motion**: 160 ms on hover, 240 ms between pages, 600 ms for figures and charts. All of it is off if the officer's device asks for less motion
