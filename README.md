<div align="center">

<img src="assets/branding/foodbridge.png" alt="FoodBridge logo" width="120">

# 🍲 FoodBridge

### Less Waste. More Plates.

*Connecting surplus food with communities that need it.*

[![Download APK](https://img.shields.io/badge/Download-APK-15803D?style=for-the-badge&logo=android&logoColor=white)](https://github.com/sourajit-01/FoodBridge/releases/download/v1.0.0/FoodBridge.apk)
[![Version](https://img.shields.io/badge/Version-v1.0.0-2563EB?style=for-the-badge)](https://github.com/sourajit-01/FoodBridge/releases)
![Android](https://img.shields.io/badge/Android-API%2024%2B-3DDC84?style=for-the-badge&logo=android&logoColor=white)

![Flutter](https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?style=flat-square&logo=dart&logoColor=white)
![Supabase](https://img.shields.io/badge/Supabase-3FCF8E?style=flat-square&logo=supabase&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-4169E1?style=flat-square&logo=postgresql&logoColor=white)
![Firebase](https://img.shields.io/badge/Firebase-FFCA28?style=flat-square&logo=firebase&logoColor=black)
![Google Maps](https://img.shields.io/badge/Google_Maps-4285F4?style=flat-square&logo=googlemaps&logoColor=white)
![Gemini](https://img.shields.io/badge/Gemini-AI-8E75B2?style=flat-square&logo=googlegemini&logoColor=white)

</div>

---

## 🌍 About

**FoodBridge** is a Flutter-powered food rescue and redistribution platform that connects donors, verified receiving organizations and volunteers. It helps coordinate surplus-food listings, collection windows and verified handoffs to reduce waste and support communities.

The application includes role-based navigation, a connected Supabase workflow and a clearly labeled on-device demo.

## ✨ Features

| Feature | Description |
| --- | --- |
| 🍱 Food donations | Publish surplus food with photos, quantities and pickup windows |
| 🔍 Smart discovery | Find donations with location-aware deterministic matching |
| 🤝 Donation requests | Request food and manage acceptance and assignment |
| 🚚 Volunteer deliveries | Coordinate pickup and delivery |
| 📍 Maps & location | View locations and directions with configured Maps services; optional foreground location sharing |
| 📱 QR verification | Verify pickup and delivery handoffs with expiring codes |
| 💬 Messaging | Participant-only conversations |
| 🔔 Notifications | In-app updates and optional Firebase push notifications |
| 📊 Impact tracking | Personal and community impact, achievements and shareable cards |
| 🌱 AI assistant | Optional Gemini sustainability education for signed-in users |
| 🛡️ Admin tools | Review verification documents, reports and audit records |
| 📴 Local storage | Save drafts, cached listings and bookmark changes with Drift |
| 🌗 Appearance | Light and dark themes with custom branding |

FoodBridge is a coordination tool, not a food-safety certification service. Live features depend on configured backend services.

## 👥 User roles

| Role | Responsibilities |
| --- | --- |
| Donor | Publish donations, review requests and generate pickup QR codes |
| Receiver | Discover food, request quantities, issue delivery codes and confirm receipt |
| Volunteer | Accept assignments, verify handoffs and coordinate deliveries |
| Administrator | Review organizations, resolve reports and manage account status |

## 📲 Download & install

<div align="center">

[![Download FoodBridge APK](https://img.shields.io/badge/Download_FoodBridge-APK-15803D?style=for-the-badge&logo=android&logoColor=white)](https://github.com/sourajit-01/FoodBridge/releases/download/v1.0.0/FoodBridge.apk)

[View all releases](https://github.com/sourajit-01/FoodBridge/releases)

</div>

1. Download `FoodBridge.apk` (90.47 MB) from the v1.0.0 release.
2. Open it on a compatible Android device and allow installation from that source if prompted.
3. Sign in, register or select **Explore demo** to try the local demonstration.

The APK is available as a testing pre-release for Android 7.0 (API 24) and above. Connected features require their configured backend services.

## 📸 App previews

<p align="center">
  <img src="docs/screenshots/01-Welcome.png" alt="Welcome" width="24%">
  <img src="docs/screenshots/04-Donor-Home.png" alt="Donor dashboard" width="24%">
  <img src="docs/screenshots/05-Create-Donation.png" alt="Create donation" width="24%">
  <img src="docs/screenshots/09-Discover.png" alt="Discover food" width="24%">
</p>

<p align="center">
  <img src="docs/screenshots/08-Receiver-Home.png" alt="Receiver dashboard" width="24%">
  <img src="docs/screenshots/11-Volunteer-Home.png" alt="Volunteer dashboard" width="24%">
  <img src="docs/screenshots/10-Impact.png" alt="Impact" width="24%">
  <img src="docs/screenshots/15-Dark-Mode.png" alt="Dark mode" width="24%">
</p>

[View all screenshots](docs/screenshots/README.md). These previews are local demo fixtures and may reflect earlier layouts, not live rescues.

## 🛠️ Tech stack

| Technology | Purpose |
| --- | --- |
| Flutter & Dart | Cross-platform application and interface |
| Material UI, Riverpod & GoRouter | Interface, state management and navigation |
| Supabase Auth | Account authentication and sessions |
| PostgreSQL & PostGIS | Donation records, permissions and location-aware matching |
| Supabase Realtime, Storage & Edge Functions | Events, private media and server workflows |
| Firebase Auth & Cloud Messaging | Optional email sign-in integration and push notifications |
| Google Maps & Geolocator | Maps, directions and location |
| Drift & SQLite | Local drafts and listing cache |
| Dio & Flutter Secure Storage | Network requests and secure session storage |
| QR Flutter & Mobile Scanner | Handoff codes and scanning |
| Gemini AI | Optional sustainability education |
| FL Chart, Flutter Animate & Lottie | Charts and animations |

## 🚀 Getting started

Use Flutter 3.50.1 and Dart 3.14 with the checked-in lockfile.

```bash
git clone https://github.com/sourajit-01/FoodBridge.git
cd FoodBridge
flutter pub get --enforce-lockfile
flutter run
```

Select **Explore demo** to try the local donation journey. For live accounts, configure Supabase and optional Google Maps, Firebase and Gemini integrations using the [deployment guide](docs/deployment.md).

### 🧪 Testing

```bash
flutter analyze
flutter test
```

Reported local verification before packaging: **zero analyzer issues and 9 passing Flutter tests**. The repository also contains integration and database checks. See [test report](TEST_REPORT.md) and [deployment guide](docs/deployment.md).

### 📦 Build APK

```bash
flutter build apk --release
```

Output: `build/app/outputs/flutter-apk/app-release.apk`.

Configure a private release signing key as described in the deployment guide. Maps and backend integrations require the applicable client configuration. Never embed server credentials in the APK.

## 🔒 Security & responsible AI

- Private data access is governed by Supabase row-level security and authorized RPCs.
- Handoff codes expire, are hashed and are consumed atomically.
- Exact pickup information is restricted to authorized participants during the relevant workflow.
- The optional sustainability assistant sends fixed educational topics, not user-entered personal or donation data, to Gemini. It never certifies food as safe.
- Keep service-role keys, provider secrets and signing credentials private.
- Live backend operations, permissions and food-handling procedures must be verified before real-world deployment.

See [security](SECURITY.md), [API and database](docs/api.md), [Firebase setup](FIREBASE_SETUP.md), [AI assistant](docs/sustainability-assistant.md) and [changelog](CHANGELOG.md).

## 📁 Project structure

| Directory | Contents |
| --- | --- |
| `lib/` | Application, features and business logic |
| `assets/` | Branding, fonts, illustrations and animations |
| `android/` | Native Android configuration |
| `supabase/` | Database migrations and Edge Functions |
| `test/` & `integration_test/` | Application tests |
| `docs/` | Guides and app previews |

## 📦 Release information

| Item | Details |
| --- | --- |
| GitHub release | [v1.0.0](https://github.com/sourajit-01/FoodBridge/releases/tag/v1.0.0) |
| Current app version in source | 0.1.0+1 |
| APK | [FoodBridge.apk](https://github.com/sourajit-01/FoodBridge/releases/download/v1.0.0/FoodBridge.apk) |
| APK size | 90.47 MB |
| Platform | Android API 24+ |
| Distribution | Testing pre-release |

iOS and web source are included; this download is Android only. Real-world deployment still requires configured services, privacy review and device testing. See [known setup requirements](docs/deployment.md).

## 👨‍💻 Developer

**Sourajit Mukherjee**

[![GitHub](https://img.shields.io/badge/GitHub-sourajit--01-181717?style=for-the-badge&logo=github)](https://github.com/sourajit-01)
[![Portfolio](https://img.shields.io/badge/Portfolio-FF4F2E?style=for-the-badge&logo=vercel&logoColor=white)](https://sourajit-dev.vercel.app/)

---

<div align="center">

**🍲 Less Waste. More Plates.**

⭐ Star the repository if you find FoodBridge useful!

Built with Flutter & Dart 💙

</div>
