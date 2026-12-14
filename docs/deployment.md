# Configure and deploy FoodBridge

## Local and production Supabase

1. Install Flutter 3.50.1, Android SDK and JDK 21. iOS builds require a Mac with a compatible Xcode. The iOS project targets iOS 16.
2. Copy `config.example.json` to `config.local.json`. Leave it blank to explore the demo.
3. Install the Supabase CLI and start a disposable local stack with `supabase start`. Deploy to a project you control with `supabase link --project-ref PROJECT_REF` and `supabase db push`. Copy the project URL and publishable key into the configuration.
4. Run `flutter run --dart-define-from-file=config.local.json`. A local Android emulator uses `http://10.0.2.2:54321`. Cloud and release builds should use HTTPS. The Android debug manifest permits local HTTP. Use a hosted HTTPS project for real-device testing.
5. Configure Supabase Auth site URL and redirect allowlist, verified SMTP, the Google provider, and the OAuth consent screen. Add `org.foodbridge.foodbridge://auth-callback` to Supabase's allowlist. In the Google OAuth client, register Supabase's callback URL. For the optional web build, register its HTTPS origin. Its default router uses hash URLs. Set `PUBLIC_LINK_BASE` to a URL like `https://app.example.com/#` if you want shareable links. Recipients can sign in first and reopen a link to see donations their role can access.
6. Provision a trusted administrator after signup in SQL Editor using the exact Auth UUID. The client cannot perform this operation.

```sql
update public.profiles set role = 'admin' where id = 'ADMIN_AUTH_UUID';
```

7. Deploy `supabase functions deploy delete-account` and `supabase functions deploy send-notifications`. The first validates the Supabase user JWT in the function before deleting that account. The worker validates an operator-owned job secret.
8. Generate a random job secret with at least 32 characters. Store it as `FOODBRIDGE_PUSH_SECRET` in Supabase Edge Function secrets and store the same value in your scheduler's secret store. POST every minute to `https://PROJECT_REF.supabase.co/functions/v1/send-notifications` with header `x-foodbridge-job`. The job also runs without Firebase credentials, handling expiry, reminders and retention.
9. Configure a Firebase app for each bundle. Supply the public Firebase config values in the Dart config and set `FCM_SERVICE_ACCOUNT_JSON` only in server secrets. Enable Firebase Cloud Messaging API and grant the service account the required project IAM permission. On iOS configure APNs in Firebase, enable Push Notifications for the Runner target, and include the APNs entitlement via your provisioning profile. Enable device notifications from the app's Settings after sign-in. Test background and terminated-app delivery on hardware.

## Maps

Create dedicated platform-restricted Google Maps SDK keys. Restrict Android by application ID and signing SHA-1. Restrict iOS by bundle ID. Set `GOOGLE_MAPS_ENABLED` to `true` in the Dart config only when both the app target and its key are configured.

- Android reads `FOODBRIDGE_MAPS_KEY` from a Gradle property or process environment.
- iOS reads the same setting from `ios/Flutter/Secrets.xcconfig`. Add `FOODBRIDGE_MAPS_KEY = YOUR_IOS_MAPS_KEY` to the file on the build machine.
- External navigation uses a Google Maps directions URL with the destination text. Native maps and camera verification are Android/iOS features.

If you want in-app road geometry and ETA, deploy the `delivery-route` Edge Function, enable the Google Routes API, and set a server-only `GOOGLE_ROUTES_SERVER_KEY` restricted to Routes API with project quotas. The function checks the caller's access through PostgREST before using the stored handoff coordinates. Both endpoints need GPS. [Google Routes configuration](https://developers.google.com/maps/documentation/routes/compute_route_directions)

## Build an Android APK

```sh
flutter pub get --enforce-lockfile
flutter build apk --debug
```

The debug APK is generated at `build/app/outputs/flutter-apk/app-debug.apk`. To include cloud settings, add `--dart-define-from-file=config.local.json`. For a release create an upload keystore and add `storeFile`, `storePassword`, `keyAlias`, and `keyPassword` to `android/key.properties`. Keep it and the keystore out of Git. Build a release APK with `flutter build apk --release --dart-define-from-file=config.local.json`, or an Android App Bundle with `flutter build appbundle --release --dart-define-from-file=config.local.json`.

On macOS select a signing team and the appropriate provisioning profile in Runner, then use `flutter build ipa --release --dart-define-from-file=config.local.json`. Validate notification permission, deep links, Maps, camera handoff, account deletion, and safe location sharing on a signed physical-device build.

## Database tests

With the local stack running, pass the local database URL from `supabase status` to psql and the concurrency test.

```sh
psql "$TEST_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/lifecycle.sql
pip install 'psycopg[binary]>=3.2,<4'
python supabase/tests/concurrent_claim.py
```

Verify a live rescue with four separate accounts, and repeat with a delayed pickup, rejected request, declined permission, expired handoff code, and concurrent claims. Keep this test traffic in a staging project.
