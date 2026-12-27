# Governments and regions

[Back to the README](../README.md)

One dashboard, one codebase, any number of governments. Everything that differs between them is in a **region config** and a **GeoJSON file**.

![The same portal opened with a Sri Lankan officer's account](images/portal-sri-lanka.jpg)
<sub>The same portal opened with a Sri Lankan officer's account. Sample data.</sub>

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
