# One for the Ages: status and release runbook

Last checked: 2026-12-08. Everything below was run, not assumed.

## What works (verified locally against a scratch Postgres)

| Area | Check | Result |
|------|-------|--------|
| Backend | 47 unit tests (`cd backend && python -m pytest`) | pass, also in a clean checkout with no `.env` or keys |
| Backend | All five game modes, start to end, plus stats, history, achievements, packs, leaderboards | pass |
| Backend | `backend/tests/check_session_integrity.py` (double answers, foreign questions, repeat `/end`, races, stats counted once) | pass |
| Web app (`mobile/`) | `npx tsc --noEmit`, `npm run build` (the Docker build step) | pass |
| React Native (`mobile-rn/`) | `npx tsc --noEmit`, `npx expo export` for iOS and Android | pass |
| Schema | `backend/schema.sql` applied to an empty database matches live (122 columns, 27 constraints, 37 indexes) | pass |

Not tested: real Firebase sign-in, the apps running on a device or simulator, and the deploy itself.

## Before the first release (needs a person with access)

1. **Rotate the database password.** The old `postgres` password was committed to this public repo from 2026-06-08
   to 2026-12-08 (data scripts, now removed). Removing it from the code does not un-publish it.
   Rotate it on the Cloud SQL instance, then update every service that uses it. Consider making the repo private.
2. ~~Apply the database migrations to live~~: done (checked 2026-12-25: no stats trigger, `ux_ofta_person_name_dob` present, no duplicate people).
3. **GCP setup:** `bash scripts/gcp_setup.sh` (prints the commands), then `APPLY=1 bash scripts/gcp_setup.sh`.
   It widens the Workload Identity provider to this repo, creates the `adanico-repo` registry and grants the deployer its roles.
4. **GitHub secrets:** the list is printed at the end of `scripts/gcp_setup.sh`. `ADMIN_API_KEY` must be set or the admin API stays off.
5. **Mobile release config:** `mobile-rn/eas.json` has placeholder Apple IDs and no `EXPO_PUBLIC_*` values for the production API URL.

## Deploy

Prod only: a bare semver tag (`1.0.0`) deploys the API to Cloud Run (`ofta-api-prod`, project `adanico-labs`) and the
web app (static export) and admin panel to Firebase Hosting (project `one-for-the-ages-35859`). There is no dev environment.

- Web app: https://one-for-the-ages-35859.web.app
- Admin: https://ofta-admin.web.app
- API: https://ofta-api-prod-pnipb73bva-uc.a.run.app

```bash
git tag 0.1.1 && git push origin 0.1.1    # watch the run, check /health, play a round
```

The workflow runs the backend tests and a web typecheck first, deploys the API, waits for `/health` to report a database
connection, then builds and deploys the web app and adds its URL to the API's allowed origins.

## Known gaps

- No marketing landing page exists.
- Offline play keeps the answers on the device (the offline bundle), so offline scores are local only and never reach a leaderboard.
- Age Guess answer options are random ages near the real one, so the real age tends to sit near the middle.
- Response time is reported by the app, so scoring still trusts the client for speed.
- OFTA's data lives in the tasc Cloud SQL instance. The runtime account needs `cloudsql.client` there (step 6 of the setup script).
  Moving OFTA to its own database in `adanico-labs` would remove that coupling.

## Still to do

Before the app stores (the apps are `mobile/` wrapped with Capacitor: `mobile/ios`, `mobile/android`, app ID `com.ofta.game`):
- Turn on Anonymous sign-in in Firebase Auth, or "Continue as guest" fails (`auth/admin-restricted-operation`).
- App Store Connect: create the app for `com.ofta.game`, then run `bundle exec fastlane ios setup_signing` in `mobile/` once
  to add its profile to the tasc match repo.
- GitHub secrets for `.github/workflows/testflight.yml`: `APPLE_ID`, `MATCH_GIT_URL`, `MATCH_PASSWORD`, `MATCH_SSH_PRIVATE_KEY`,
  `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY` (the same values tasc uses).
- Play Console: create the app for `com.ofta.game`, upload the first AAB by hand, and add
  `github-deployer@adanico-labs.iam.gserviceaccount.com` as a user with release rights.
- Android upload keystore and GitHub secrets for `.github/workflows/playstore.yml`: `ANDROID_KEYSTORE_BASE64`,
  `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.
- `mobile-rn/` (the Expo version) is not used; delete it once the Capacitor apps are in the stores.
- Rotate the leaked database password (see step 1 above).

After launch:
- Check answer times on the server (scoring trusts the time the app reports).
- Make the Age Guess answer options less predictable.
- Decide whether offline scores should reach the leaderboards.
- Build a landing page.
- Clean up the old setup docs.
