# FoodBridge verification

## Passed locally

- Dart static analysis: no issues.
- In the previous revision, eight focused tests on the desktop Flutter test engine: onboarding controls, food-safety matching, rejection of expired listings, role-separated demo handoff and replay rejection, route geometry, offline bookmark retry and account isolation, the demo AI guard, and entry into donor demo mode.
- One Flutter widget navigation and capture test rendered 15 screens at a mobile viewport, including the four role dashboards, donation screens, profile, assistant, and dark mode. This used labeled demo data and mocked local storage.
- In the previous revision, the sustainability endpoint was checked with mocked requests for auth, input, configuration, quota, and the successful provider response.

## Not verified

No Android APK or physical-device test, no complete platform test suite, and no live Supabase login or database, live Gemini response, maps, or push delivery were verified in this run. The screenshots show actual Flutter widgets with local demo content, not live transactions. Production services must be configured and tested separately.

## Firebase login update
- The dedicated Spark project has Android registration and Email/Password enabled.
- Three local tests passed for the identity verifier with the Google API mocked: stable account separation, invalid proof rejection, and account validation (including unverified/revoked credentials).
- Dart analysis: no errors or warnings; the existing push notification code has four deprecation notices after the plugin update.
- The Firebase Android client configuration was not available locally. The Supabase bridge was not deployed to a hosted project, and no Android live sign-in, verification email, password reset, or cross-account donation flow was verified.

## Live Android verification on Windows

- Applied and checked all seven database migrations on the free FoodBridge Supabase project.
- Deployed Firebase sign-in with Supabase gateway JWT verification enabled.
- Verified two synthetic Firebase accounts exchanged credentials for independent Supabase sessions. The Pixel 7 Android emulator passed the sign-in, donor role setup, and donor dashboard walkthrough, and captured six real screens. The sign-up and reset forms were opened, but email delivery was not tested.
- A test donor listing appeared to a separate NGO account. The pickup address stayed private, and the unverified NGO could not claim it. The temporary listing was cancelled and its test sign-ins were removed.
- Verified-org claim, volunteer pickup and physical-device testing were not run end-to-end. The separate account-deletion, optional Gemini, maps, and push deployment were not verified.
