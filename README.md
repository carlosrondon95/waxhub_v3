# 🎧 WaxHub — Elevate Your Vinyl Collection

![Flutter](https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white)
![Firebase](https://img.shields.io/badge/Firebase-FFCA28?style=for-the-badge&logo=firebase&logoColor=white)
![Cloudflare Workers](https://img.shields.io/badge/Cloudflare_Workers-F38020?style=for-the-badge&logo=cloudflare&logoColor=white)
![OpenStreetMap](https://img.shields.io/badge/OpenStreetMap-7EBC6F?style=for-the-badge&logo=openstreetmap&logoColor=white)

**Cross-platform app (Android + Web)** for managing a vinyl collection: catalogue
records with Discogs metadata, organise them into lists, and find record shops
nearby.

The whole stack runs on free tiers, with no billing account and no API keys in
the client.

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
  └─ BFF (Cloudflare Worker, ./bff)
       ├─ Discogs          search and release detail; credentials stay server-side
       ├─ Overpass (OSM)   record shops (shop=music), cached per area
       ├─ Image proxy      Discogs hosts only, adds CORS for Flutter web
       └─ Media (KV)       avatars and manually uploaded covers
```

- **No secrets in the client.** The app only holds public Firebase identifiers.
  Every BFF call carries the user's Firebase ID token, which the Worker
  verifies.
- **Firestore rules** (`firestore.rules`) restrict every document to its owner
  and validate its shape; they are covered by emulator tests.
- **State management:** Provider. Providers receive their repositories through
  the constructor so they can be tested without Firebase.

| Layer | Technology |
|---|---|
| App | Flutter, Material 3, Provider, go_router |
| Auth and data | Firebase Auth, Cloud Firestore (free Spark plan) |
| BFF | Cloudflare Workers, Hono, Workers KV (free plan) |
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
bff/              Cloudflare Worker (TypeScript)
firestore-tests/  security rules tests (Firestore emulator)
test/             Flutter unit tests
config/           --dart-define files per environment
```

---

## 🛠️ Running locally

Requirements: Flutter 3.32+, Node 22+, Java 11+ (for the Firebase emulators)
and the Firebase CLI (`npm install -g firebase-tools`).

```bash
# 1. BFF on http://localhost:8787 (accepts Auth emulator tokens)
cd bff
npm install
cp .dev.vars.example .dev.vars   # add your Discogs key and secret
npm run dev:emulator

# 2. Firebase emulators: Auth (9099), Firestore (8080), UI (4000)
firebase emulators:start --only auth,firestore --project waxhub95

# 3. The app, pointed at the emulators and the local BFF
flutter pub get
flutter run -d chrome --dart-define-from-file=config/dev.json
```

`config/dev.json` sets `USE_EMULATORS=true` and `BFF_URL`. On the Android
emulator the app reaches the host machine at `10.0.2.2` automatically. The
Android app requires Android 7.0 (API 24) or later.

### Tests

```bash
flutter analyze && flutter test          # app
cd bff && npm test                       # BFF
cd firestore-tests && npm install && npm run test:emulator   # Firestore rules
```

---

## 🚢 Deploying

1. **BFF:** see [`bff/README.md`](bff/README.md) (`wrangler login`, create the KV
   namespace, set the Discogs secrets, `wrangler deploy`).
2. **Firestore rules:** `firebase deploy --only firestore:rules`.
3. **App:** copy `config/prod.example.json` to `config/prod.json` with the
   deployed BFF URL, then build:

   ```bash
   flutter build web --release --dart-define-from-file=config/prod.json
   firebase deploy --only hosting        # optional: free Firebase Hosting
   flutter build apk --release --dart-define-from-file=config/prod.json
   ```

Google Sign-In on Android needs the app's SHA-1 fingerprint registered in the
Firebase console.

---

## 🎥 Demo video

▶️
**[Watch Demo](https://drive.google.com/file/d/17KulAnAmPQrUlADC_V2btoYp8bflnsLh/view?usp=sharing)**
(recorded with the original 2025 version)

---

## 🎯 Purpose

WaxHub started as the final project for a **Higher National Diploma in
Cross-Platform Application Development (CFGS DAM)** and was later rebuilt to
run at zero cost, with a proper security model and a tested backend.

## 🙏 Credits

- Record data provided by [Discogs](https://www.discogs.com). This application
  uses Discogs' API but is not affiliated with, sponsored or endorsed by
  Discogs.
- Map data © [OpenStreetMap](https://www.openstreetmap.org/copyright)
  contributors, available under the Open Database License.

## 📄 License

MIT License.
