# 🎧 WaxHub — Elevate Your Vinyl Collection

![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Firebase](https://img.shields.io/badge/Firebase-FFCA28?style=for-the-badge&logo=firebase&logoColor=white)
![Netlify](https://img.shields.io/badge/Netlify-00C7B7?style=for-the-badge&logo=netlify&logoColor=white)
![OpenStreetMap](https://img.shields.io/badge/OpenStreetMap-7EBC6F?style=for-the-badge&logo=openstreetmap&logoColor=white)

**Cross-platform app (Android + Web)** for managing a vinyl collection: catalogue
records with Discogs metadata, organise them into lists, and find record shops
nearby.

No Google billing account is involved and no API keys ship in the client. Opening
the app is enough: it talks to the deployed backend by default.

**Live:** https://waxhub-app.netlify.app

---

## 🚀 Features

### 🔍 Cataloguing

- **Discogs autofill:** pick an artist and a release and the record is filled in
  with cover, year, label, genre, styles, format, country and tracklist.
- **Manual entry:** every field can be typed by hand for records Discogs does
  not have, including a cover picked from the gallery.
- **Duplicate warning** when a release is already in the collection.

### 🎛️ Collection

- **Search** by title, artist, genre, label, year or style, ignoring accents.
- **Sort** by title, artist, year or date added; **list, grid and carousel**
  views. The chosen view and order are remembered.
- **Favourites**, **custom lists** (a record can belong to several) and a
  separate **wishlist** for records still to buy.
- **Undo** after deleting a record.
- **Usage report:** collection size, records added and favourited per period,
  top artists, genres and decades. Computed on the device, no extra reads.
- **Offline:** the collection can be browsed and edited without a connection
  and syncs when it returns.

### 🏪 Record shop map

- Nearby shops from **OpenStreetMap**, sorted by distance, with address,
  opening hours and contact when available.
- **Search this area** after moving the map; it works without location
  permission too.
- **Directions** open in the device's maps app.
- Optional local notification when a shop is within 1 km.

### 👤 Account

- Email/password with email verification, or Google Sign-In.
- Unique usernames, avatar, email and password changes, account deletion that
  removes all of the user's data.
- Light, dark and system themes.

---

## 🧱 Architecture

```text
Flutter app (Android + Web)
  ├─ Firebase Auth        email/password and Google sign-in
  ├─ Cloud Firestore      usuarios, usernames, discos, usuarios/{uid}/listas
  └─ BFF (Netlify Functions, ./bff), same site as the web app
       ├─ Discogs          search and release detail; credentials stay server-side
       ├─ Overpass (OSM)   record shops (shop=music), cached per area
       ├─ Image proxy      Discogs hosts only, adds CORS for Flutter web
       └─ Media (Blobs)    avatars and manually uploaded covers
```

- **No secrets in the client.** The app only holds public Firebase identifiers.
  Every BFF call carries the user's Firebase ID token, which the BFF
  verifies.
- **Firestore rules** (`firestore.rules`) restrict every document to its owner
  and validate its shape; they are covered by emulator tests.
- **State management:** Provider. Providers receive their repositories through
  the constructor so they can be tested without Firebase.

| Layer | Technology |
|---|---|
| App | Flutter, Material 3, Provider, go_router |
| Auth and data | Firebase Auth, Cloud Firestore (free Spark plan) |
| Web hosting and BFF | Netlify: static hosting, Functions, Blobs (Hono) |
| Map | flutter_map with OpenStreetMap tiles, Overpass API |
| Metadata | Discogs API |

---

## 📁 Project structure

```text
lib/
├── core/         config, theme, validators, dialogs, image helpers
├── models/       VinylRecord, Track, RecordList, Shop, stats…
├── services/     BFF client, Firestore repositories, account, notifications
├── providers/    session, collection, lists, map, record form
├── routes/       go_router configuration
├── screens/      app, disco, listas, settings
└── widgets/      reusable UI
bff/              BFF as Netlify Functions (TypeScript)
netlify.toml      Netlify site: web build + functions
tool/deploy.ps1   Build and publish to Netlify
firestore-tests/  security rules tests (Firestore emulator)
test/             Flutter unit tests
config/           --dart-define files per environment
```

---

## 🛠️ Running locally

Requirements: Flutter 3.32+ and Node 22+.

```bash
flutter pub get
flutter run -d chrome
```

That is all: with no flags the app uses the deployed BFF and the real Firebase
project. The Android app requires Android 7.0 (API 24) or later.

### Working on the backend

To develop against local services instead (Firebase emulators and the BFF run by
`netlify dev`), you also need Java 11+ and the Firebase CLI
(`npm install -g firebase-tools`):

```bash
# 1. Firebase emulators: Auth (9099), Firestore (8080), UI (4000).
#    Use the real project id so tokens match the app and the BFF.
firebase emulators:start --only auth,firestore --project waxhub95

# 2. Web build + BFF on http://localhost:8888
#    (.env in the repo root holds DISCOGS_KEY and DISCOGS_SECRET)
npm --prefix bff install
npx netlify-cli dev

# 3. The app, pointed at the emulators and the local BFF
flutter run -d chrome --dart-define-from-file=config/dev.json
```

`config/dev.json` sets `USE_EMULATORS=true` and `BFF_URL`. On the Android
emulator the app reaches the host machine at `10.0.2.2` automatically.

### Tests

```bash
flutter analyze && flutter test          # app
cd bff && npm test                       # BFF
cd firestore-tests && npm install && npm run test:emulator   # Firestore rules
```

---

## 🚢 Deploying

The web app and the BFF are one Netlify site (`netlify.toml`). The web is built
locally, because Netlify's build image does not include Flutter, and uploaded
together with the functions:

```powershell
npx netlify-cli login        # once
.\tool\deploy.ps1            # build + deploy to production
.\tool\deploy.ps1 -Preview   # deploy to a temporary preview URL
```

- **Secrets:** `DISCOGS_KEY` and `DISCOGS_SECRET` are environment variables of the
  Netlify site (`npx netlify-cli env:import .env`).
- **Firestore rules:** `firebase deploy --only firestore:rules`.
- **Android:** `flutter build apk --release`. Google Sign-In needs the app's SHA-1
  fingerprint registered in the Firebase console.
- **Auth domains:** the site domain must be listed under Authentication → Settings
  → Authorized domains in the Firebase console for Google sign-in on the web.

---

## 🎥 Demo video

▶️
**[Watch Demo](https://drive.google.com/file/d/17KulAnAmPQrUlADC_V2btoYp8bflnsLh/view?usp=sharing)**
(recorded with the original 2025 version)

---

## 🎯 Purpose

WaxHub started as the final project for a **Higher National Diploma in
Cross-Platform Application Development (CFGS DAM)** and was later rebuilt
without pay-per-use services, with a proper security model and a tested
backend.

## 🙏 Credits

- Record data provided by [Discogs](https://www.discogs.com). This application
  uses Discogs' API but is not affiliated with, sponsored or endorsed by
  Discogs.
- Map data © [OpenStreetMap](https://www.openstreetmap.org/copyright)
  contributors, available under the Open Database License.

## 📄 License

MIT License.
