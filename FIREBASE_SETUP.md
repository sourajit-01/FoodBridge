# FoodBridge Firebase email sign-in

The FoodBridge Firebase project is `foodbridge-90003` (Spark). Its Android app `com.sourajit.foodbridge` is registered and its Email/Password provider is enabled. Billing was not upgraded. Firebase handles new users' email/password, verification and resets. Supabase still stores FoodBridge's donations, profiles, messages, roles, and media.

## Connect the app

1. In the [Firebase project overview](https://console.firebase.google.com/project/foodbridge-90003/overview), download the Android app's `google-services.json`. Use its matching Android client entry to fill the project ID, project number (sender ID), Android app ID and Android API key in a local copy of `config.example.json`. The app initializes Firebase with these values; the JSON does not have to be committed.
2. With the **existing** authorized FoodBridge Supabase project or a staging clone, apply the new `20261209000200_firebase_session.sql` migration, then deploy `firebase-session` with gateway JWT verification enabled (the function also validates the Firebase credential with Google). Set server-side `FOODBRIDGE_FIREBASE_PROJECT_ID` and `FOODBRIDGE_FIREBASE_API_KEY` to the same Firebase project and a server-compatible Auth API key. Generate a private stable `FOODBRIDGE_IDENTITY_SECRET` with at least 32 random bytes encoded as base64 and keep it only in the existing project's Supabase secrets. Do not rotate this secret without a migration plan: it derives each Firebase account's stable FoodBridge identity.
3. Add the existing Supabase URL, **publishable** key, and the **public legacy anon JWT** as `SUPABASE_BRIDGE_ANON_JWT` to local config, set `FIREBASE_EMAIL_SIGN_IN` to `true`, then run `flutter run --dart-define-from-file=config.json` on Android. This flow does not require Firebase Functions, Firestore or Blaze.
4. Verify registration, email verification, sign-in, sign-out, and password recovery on Android. Create two verified test accounts, give them donor and NGO roles, and exercise the real donation/pickup flow before rolling this out. An Android app registration is not an end-to-end sign-in test.

## Existing accounts

Use **Use an existing FoodBridge account** to access an existing Supabase identity. Firebase identities are separate; there is no automatic merge based on email. The bridge exchanges a valid, verified Firebase credential for a normal Supabase session while preserving the existing database authorization model. Do not send or log the bearer credentials or the one-time Supabase proof. If access must be revoked, disable the Firebase identity and revoke the existing Supabase sessions; a Firebase reset alone does not terminate a Supabase session already issued. For deletion, remove the FoodBridge account data and have the Firebase project administrator remove its separate sign-in. Push notifications are optional and not verified by this setup.

