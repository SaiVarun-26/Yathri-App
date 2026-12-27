# Privacy and security

[Back to the README](../README.md)

## Where each piece of data lives

### Only on the phone

- Exact route
- GPS coordinates
- Names given to places
- Vehicle details

These are also left out of Android's backup.

### In the person's own account

For someone who signs in with Google, a profile: account number, name, email address, link to the Google picture, country, whether they share anonymous summaries, and the dates of the first and latest sign-in. Someone without an account has no profile.

A private copy of each trip, under the account number:

- Origin and destination zone (about 1 km)
- Start and end time, and when the copy was last changed
- Distance, time spent moving, top speed and cost
- Transport mode, how sure the app was of it, and whether the user corrected it
- Whether the trip was shared

No other user and no officer can read it. Whoever administers the Firebase project can open it in the console, so that project should be run by the FlowAtlas team and not by the department that receives the summaries.

### Sent to the government, only with consent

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
