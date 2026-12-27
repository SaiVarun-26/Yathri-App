# Setting up, running and releasing

[Back to the README](../README.md)

## Install dependencies

```bash
flutter pub get
```

## Run the citizen app

```bash
flutter run
```

## Run the Government portal

```bash
flutter run -d chrome -t lib/admin_main.dart
```

Sign in with a government account (see [Firebase Setup](#firebase-setup)). There is no other way in, and nothing about any account is built into the portal.

The header shows the officer, government, region, country, role and environment. A development build says **Development** and a release build **Production**. For a test site, build with `--dart-define=YATHRI_ENVIRONMENT=staging`.

The switch between live and sample data, and how to check that phones are getting through, are described in [portal.md](portal.md#live-and-sample-data).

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

Or on Vercel, which builds it by itself. The portal is live at **https://flowatlas-live.vercel.app**. The first address, https://flowatlas-ten.vercel.app, opens the same site.

```bash
npx vercel --prod
```

The first run asks you to sign in and to name the project. Keep the settings it finds. `vercel.json` and `tool/vercel/build.sh` tell Vercel how to build, with the Flutter version set in the script, and `.vercelignore` limits what is uploaded to the portal's own code. If the project is connected to GitHub instead, set the branch to release from under **Settings > Environments > Production**. Previews of other branches are marked **Staging** in the header.

Vercel Web Analytics counts visits to the portal. It sets no cookies and receives no trips and no account details. The citizen app has no analytics.

Only officers can get past the sign-in page, but anyone can open it, so deploy the [database rules](#firebase-setup) first.

## Map tiles

Maps use OpenStreetMap's public tile server, which is meant for light use. For a public launch, choose a tile provider and add this to the run and build commands:

```bash
--dart-define=YATHRI_TILE_URL="https://tiles.example.com/{z}/{x}/{y}.png"
```

## Firebase Setup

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
