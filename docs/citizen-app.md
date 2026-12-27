# The citizen app

[Back to the README](../README.md)

## Your account

- **Continue with Google.** One tap, and no password to make up
- You stay signed in, and your diary comes back on a new phone. Routes do not, because they never leave the old one
- You can use the app without an account and sign in later without losing anything
- Settings is where you sign out or delete the account. The Privacy page shows what is stored about you and lets you download it

## Automatic trip detection

The app runs quietly in the background, with the screen off too, and moves between three states: waiting, checking and travelling.

| What happens | When |
|---|---|
| A trip starts | You have kept moving for about 120 m |
| A trip ends | You have not moved for 3 minutes |
| A trip is dropped | It was shorter than 300 m or 2 minutes |
| A GPS point is ignored | It is less accurate than 50 m, or implies an impossible speed |

These values are in `DetectionConfig`, in `lib/features/trips/services/trip_detection_engine.dart`. The engine has no Flutter in it, so the same code runs in the background service and in the tests.

## Transport mode detection

The app recognises walking, running, cycle, bike or scooter, car, auto, taxi, bus, metro and train. It measures, from GPS:

- typical speed, top speed and how steady the speed is
- stops per kilometre, and the share of time spent standing still
- how hard the vehicle speeds up and brakes
- how much it turns

Each mode has a typical value and spread for every measurement, and the closest match wins. Two more things count: how common each mode is, including which vehicle you own, and trips you have corrected before. Corrections stay on the phone.

If the app is less than 60% sure, it writes "Probably Bus" instead of "Bus". You can tap the mode to correct it.

The code is in `lib/features/trips/services/mode_classifier.dart`.

## Diary

Every trip is kept with its start and end time, distance, duration, route, mode and estimated cost, grouped by day. You can search by place or mode, and give your own names to places.

## Insights

For this week, this month or all time: distance, number of trips, travel time, cost, average commute, your usual mode, the places you visit most, your busiest day and hour, and an estimate of CO₂. The green score compares your trips with driving the same distance: 100 is walking or cycling, and 0 is as much as a car.

There is also a monthly and a yearly report that you can share as a picture.

## Fuel and fares

Tell the app what you drive, its mileage and the price of fuel. It divides the distance by the mileage and multiplies by the price, then adds this up by day, week, month and year. For buses, autos, taxis and trains it estimates the fare. If you have no vehicle, only fares are counted.

## Rewards

Trips earn XP and move you up through levels. There are achievements, challenges that start again each month, goals you set yourself, and a streak for days without a private motor vehicle. Offers from partners can be listed here as well.

## Reminders and notices

If you make the same trip at about the same time on several days, the app can remind you when you usually leave. It also shows notices published by the government of the region you are in. The phone reads every region's notices and picks the right ones itself, so the server is never told where you are.

## Privacy page

Shows what is stored and where, what was shared and when, and a privacy score. From here you can turn sharing on or off, download everything the app holds about you, or delete it.

## Design

Everything the app is drawn from is in `lib/core/theme` and `lib/core/widgets`.

- **Colour**: white panels on `#F6F7F5` with a thin line around them, and one accent, a deep green. Gold marks where a trip starts, and red is only for deleting
- **Type**: Inter, the same bundled font as the portal, with figures of equal width so numbers line up
- **Shape**: no shadows and no gradients. Lists share one panel with lines between the rows, instead of a card for each
- **Spacing and motion**: `Gaps` and `Motion` hold the only values used. Movement stops when the phone asks for less
- **Every page** has a loading and an empty state, and is tested at five sizes from a small phone to a tablet, with text up to twice as large

Pages rebuild only when a value they show has changed. Tabs are built when first opened, the diary builds a day at a time, and a hidden tab listens to nothing.
