# FamilyApp 1.2.2 (build 122)
Base: uploaded 0.1.18. No database migration or reset required.

## Deployment
1. Back up Firestore and retain previous source. Use two distinct Firebase Auth accounts with the same householdId in members.
2. In functions run npm install, then npx web-push generate-vapid-keys. Keep private key secret; never commit it. Set Firebase secrets using `firebase functions:secrets:set WEB_PUSH_PUBLIC_KEY` and `firebase functions:secrets:set WEB_PUSH_PRIVATE_KEY` (project seafood-38304). Retain keys across releases.
3. Run `firebase deploy --only functions,firestore:rules --project seafood-38304` with an authorized account. Functions deployment may require Blaze billing. Existing callable functions remain in source.
4. Push source to existing GitHub Pages repository; wait for workflow tests and deployment. Web push uses a dedicated service worker; Flutter generated PWA worker disabled for release to avoid competing registrations. Existing offline SQLite retained; offline shell behavior needs regression testing.
5. On each iPhone (iOS 16.4+), Safari > Share > Add to Home Screen. Open installed app, sign in, tap bell then notification activation icon, allow notifications. If old service worker interferes, close/reopen and check registration before reinstalling; sync pending entries before removing app.
6. Test each direction: create purchase, create sale, edit pending sale, confirm, cancel, settlement, expense. Test locked screen, background, offline queue and reconnect, unread counts, logout. Native Android background push is not implemented in this release.

## Limitations
Home-screen badge is exact while app receives Firestore snapshots; background push sets an attention dot (OS dependent), not an exact count. Push delivery depends on OS, network and permission. Push opens app home, not exact receipt. Category badges use existing notification title/type; cancellation can be ambiguous. Read in inbox to clear. Existing notices are not replayed as push. Push sends only generic action title to lock screen, no amounts/customer names. Existing Firestore household rules remain broad; security hardening requires separate regression review. No live deployment or Flutter SDK in build environment; do not consider production accepted until CI and real-device tests pass.
