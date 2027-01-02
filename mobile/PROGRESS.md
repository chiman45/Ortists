# Ortists Mobile App — Progress Tracker

> **For Claude:** Read `PRD.md` first. Pick the **first unchecked task** whose
> dependencies are done. When you finish one, tick it, add a line to the Log
> (date, task id, one sentence), and note any decision in Decisions.
> Status markers: `[ ]` todo · `[~]` in progress · `[x]` done · `BLOCKED: …` waiting on the user.

**Current phase:** Device testing of Phases 4–7 (all built 2026-12-09, analyze clean, 40 tests pass; none of the new screens has been used on a device yet)
**Last updated:** 2026-12-09

---

## Phase 0: Backend prerequisites (Next.js repo)

- [x] **P0-1** Secure the API: use Clerk `auth()` in every mutating or private route (see PRD §6). Ignore client-sent `userId`. Website must keep working.
  - [x] posts (`posts`, `posts/[id]`)
  - [x] comments, follows, follows/list
  - [x] profile/sync, settings, stats
  - [x] notifications (all 3)
  - [x] hire-requests (+ `[id]`), messages, ratings
  - [x] stories (all 4)
  - [x] create-order, verify-payment (check the webhook signature is verified)
  - [x] upload (old route), signed-url
- [~] **P0-2** (Guest checks done with curl; still needs one signed-in Bearer test from the app in P2-4.) Check that `auth()` accepts `Authorization: Bearer <token>` from a non-browser client (curl test with a real session token).
- [x] **P0-3** Push: `device_tokens` migration + `POST/DELETE /api/devices`.
- [ ] **P0-4** BLOCKED: Firebase project. Push: send FCM when a notification row is created (shared helper). Needs P2-8.
- [ ] **P0-5** BLOCKED: needs the Android signing SHA-256 and Apple Team ID (P8-2). Serve `/.well-known/assetlinks.json` and `/.well-known/apple-app-site-association` for deep links.
- [ ] **P0-6** BLOCKED: user must create the Clerk **production** instance (DNS, Google OAuth client, 30-day sessions). Then: user-ID migration script (old dev IDs → new prod IDs across all tables).
- [x] **P0-7** (2026-11-20: `create-order` removed. Use `POST /api/checkout/quote` and `POST /api/checkout/pay` with `{postIds, addressId}`; cart is `GET/POST/DELETE /api/cart`. Needs migration 020.) `create-order` took the amount from the client.
- [x] **P0-8** Several routes insert notifications with `post_id` set to a non-post id (follows, hire requests, messages), which breaks the FK and silently drops them. Add `target_id`/`link` columns or stop setting `post_id`.
- [x] **P0-9** `/api/signed-url` for the `deliverables` bucket only checks login, not project membership.
- [x] **P0-10** Middleware answers 404 (not 401) for signed-out calls to protected API routes. Make API routes return JSON 401 so the app can show "please sign in".

## Phase 1: Project setup

- [x] **P1-1** `flutter create` in `mobile/` with org `art.ortist` (confirm IDs first: PRD §12). Android + iOS only.
- [x] **P1-2** Add packages from PRD §3; strict lints; `dev` / `prod` flavors with `--dart-define` for the API base URL.
- [x] **P1-3** Folder structure (PRD §4), dio client + error mapping, auth interceptor stub.
- [x] **P1-4** Theme: tokens from PRD §8 as `ThemeExtension`, Inter font, primary gradient button, yellow Follow button, inputs, chips, cards.
- [x] **P1-5** go_router with bottom nav shell (Feed · Gallery · Create · Hiring · Profile) and placeholder screens.
- [x] **P1-6** CI-ready scripts: `flutter analyze`, `flutter test`, format check.

## Phase 2: Auth

- [x] **P2-1** Spike (see Decisions): does `clerk_flutter` support email+password + email code, Google OAuth, session JWT, sign-out? Write the result in Decisions.
- [~] **P2-2** (Built + widget-tested with fakes. NOT yet run against real Clerk on a device.) Implement sign-up (email, phone, password; phone uniqueness check via `/api/profile/phone`; email code).
- [~] **P2-3** Email sign-in built (incl. emailed-code second step), same caveat as P2-2. Google sign-in built (Android): `google_sign_in` 7.2.0 → Clerk `idTokenSignIn(google)`, needs `--dart-define=GOOGLE_WEB_CLIENT_ID`. Works on the phone (2026-12-31). iOS client not made yet.
- [~] **P2-4** (Done in code: Clerk persists the session, `tokenGetterProvider` sends the Bearer token, logout on the Profile tab. Real Bearer call against the API still unverified: finishes P0-2.) Session: secure storage, token refresh in the interceptor, logout.
- [x] **P2-5** Post-login gates: agreements (`agreement_version`) and phone required.
- [x] **P2-6** (`requireLogin(context, ref)` in `features/auth/widgets/login_prompt.dart` — call it before every like/follow/comment/buy/post.) Guest mode: browsing allowed, login sheet on any action.
- [x] **P2-7** Profile sync on first login (`POST /api/profile/sync`).
- [x] **P2-9** Device test of the whole login flow. Run: `flutter run --dart-define=CLERK_PUBLISHABLE_KEY=pk_…` with `npm run dev` running. Needs **Native API** enabled in the Clerk dashboard. The local `Pixel_9` emulator hung at Vulkan init on 2026-11-16 (try `-gpu swiftshader_indirect` or a real phone).
- [x] **P2-10** Forgot password (Clerk `reset_password_email_code`).
- [ ] **P2-8** BLOCKED: Firebase project (user). Then add FCM, register the device token after login, remove it on logout.

## Phase 3: Core: feed & posts

- [x] **P3-1** Models: Post, Profile, Comment, ReactionCounts (from the real `route.ts` responses).
- [x] **P3-2** Feed: masonry grid, Latest/Popular, pull to refresh, infinite scroll (`limit=24`).
- [ ] **P3-3** DEFERRED until the user answers PRD §12 (stories in v1?). Stories row (read only) — or skip if stories are out of v1 (PRD §12).
- [x] **P3-4** (Price is shown; the Buy button comes with checkout in P6-2. Tapping the artist opens their profile in P5-2.) Post detail: image zoom, artist row, title/meta, price block, related posts.
- [x] **P3-5** Like button: tap to like / un-like, optimistic + revert. (The emoji picker was removed 2026-12-31 to match the website.)
- [x] **P3-6** Save, share (`share_plus` with an `ortist.art/feed/{id}` link), comments list + add comment.
- [x] **P3-7** (`FollowChip(userId:)` in `post_detail_screen.dart`; used on posts and search results. Reuse it on profiles.) Follow button (yellow) everywhere, optimistic.
- [x] **P3-8** Search: posts + accounts.

## Phase 4: Create post

- [~] **P4-1** (built without crop: `image_cropper` not installed; not device-tested) Pick or take multiple photos, crop, compress (≤2560px, JPEG 88%).
- [~] **P4-2** (built, not device-tested) Upload via `/api/upload/sign` + signed URL, with progress and retry.
- [~] **P4-3** (built, not device-tested) Post form: caption/title/category/tags, "for sale" (price, size) → `POST /api/posts`. Clear error banner on failure.
- [~] **P4-4** (built, not device-tested) Edit + delete own post.

## Phase 5: Profiles

- [~] **P5-1** (built, not device-tested) My profile: header, stats, tabs (Posts / Gallery / Saved / Hires).
- [~] **P5-2** (built, not device-tested) Public profile `/u/{username}`: Follow / Hire / Share.
- [~] **P5-3** (Basic Info, Availability, Pricing, avatar; no banner upload; not device-tested) Edit profile sheet: Basic Info, Services, Availability, Pricing; avatar upload.
- [~] **P5-4** (built, not device-tested) Followers / following lists.

## Phase 6: Commerce & hiring

- [~] **P6-1** (built, not device-tested) Gallery (shop) screen.
- [~] **P6-2** (built; Razorpay key is LIVE so payment was never opened: user must test one real purchase) Checkout: addresses, shipping rates, Razorpay, verify payment.
- [~] **P6-3** (built, not device-tested) Orders list + detail + tracking.
- [~] **P6-4** (built, not device-tested) Hiring: browse artists, hire request form.
- [~] **P6-5** (built; chat polls every 5s, no online/typing; not device-tested) My hires / project detail: status stepper, chat (`/api/messages`), accept/decline for artists.
- [ ] **P6-6** Ratings.

## Phase 7: Notifications & polish

- [~] **P7-1** (built, not device-tested) Notifications screen.
- [ ] **P7-2** Push handling: tap opens the right screen (foreground, background, terminated).
- [x] **P7-3** Deep links: `/feed/{id}`, `/u/{username}`. (Android asks "open with" until P0-5 serves assetlinks.json.)
- [x] **P7-4** Settings: account, notification prefs, logout, delete account.
- [~] **P7-5** (loading states done: skeletons on every screen; empty/error and accessibility pass still to do) Empty, loading and error states pass on every screen; accessibility pass.
- [ ] **P7-6** Crashlytics; performance check (cold start, feed fps).

## Phase 8: Release

- [ ] **P8-1** App icons, splash screen, store screenshots.
- [ ] **P8-2** BLOCKED: Play Console + Apple Developer accounts (user). Signing keys.
- [ ] **P8-3** Internal testing build (Play internal track + TestFlight) with Garav, Tribhuvan and others.
- [ ] **P8-4** Fix tester feedback.
- [ ] **P8-5** Store listings, privacy policy link (`/privacy`), data-safety forms. Submit.

---

## Decisions

| Date | Decision | Why |
|---|---|---|
| 2026-11-16 | Flutter for the mobile app; no PWA | User's choice |
| 2026-11-16 | App uses the existing Next.js API, never the database directly | Keeps permission checks on the server; one backend |
| 2026-11-16 | Dark theme only in v1 | Matches website default; fewer screens to test |
| 2026-11-16 | App IDs `art.ortist.app` (Android + iOS), name "Ortists" | Proposed in PRD; change before first store upload if needed |
| 2026-11-16 | Plain Riverpod 3 providers, no codegen (yet) | Less build_runner churn; can add `riverpod_annotation` later |
| 2026-11-16 | `google_fonts` pinned to 8.x | 9.x depends on `material_ui`, whose `TextTheme` clashes with `flutter/material` |
| 2026-11-16 | Auth: `clerk_flutter` 0.0.18-beta with **custom UI** (`ClerkAuth.of(context)`: `attemptSignUp`, `attemptSignIn`, `sessionToken().jwt`, `signOut`) | Supports email+password+code, Google, session JWT. Beta + community-maintained: pin the exact version, wrap it behind our own `AuthRepository` so it can be swapped |
| 2026-11-16 | Google sign-in on Android uses native `google_sign_in` → `auth.idTokenSignIn(provider: google)`; WebView `ssoSignIn` only on iOS | Google blocks OAuth in in-app browsers. Needs Google Cloud OAuth clients (Web + Android + iOS), done with the Clerk production setup |
| 2026-11-16 | Phone goes in Clerk `unsafeMetadata` (`attemptSignUp(metadata:)`, found in the SDK source) **and** in `POST /api/profile/sync` right after the code is verified | Same as the website; the sync call means the phone step is skipped for app sign-ups |
| 2026-11-16 | Agreement version comes from new public `GET /api/agreements`, not a constant in the app | Old app versions must still re-ask when the documents change |
| 2026-11-16 | `ClerkAuthState` is created outside the widget tree and never has an `errorStream` listener | Without a listener Clerk throws `ClerkError`, which `ClerkAuthRepository` maps to `AuthException` |
| 2026-11-16 | Debug Android builds allow cleartext http (debug manifest only) | To reach `http://10.0.2.2:3000`; release stays https-only |
| 2026-11-16 | User must enable **Native API** in Clerk dashboard → Native applications | Required by clerk_flutter |

## Log

- 2027-01-02 — Wall mockup on for-sale posts, as on the website: `gallery/widgets/wall_preview.dart` draws the same room (84" sofa for scale) and hangs the artwork at its listed size, parsed by `gallery/utils/dimensions.dart` (port of `src/lib/dimensions.ts`). Post artwork corner 29 = the floating Back circle (21) + its 8 inset, so the two curves are concentric. 62 tests pass.
- 2027-01-02 — Owner's round 2: Back works after publishing (feed tab with the new post on top; a post with nothing underneath goes Back to the feed); `openOnce` returns to a post/cart/profile already in the stack instead of stacking copies (`app/navigation.dart`, test added). Post page: no top bar, artwork rounded (`Radii.artwork` 22, feed tiles 14) with a floating frosted Back, Edit sits beside Share for the owner. Ortists icon set (`core/theme/ort_icons.dart`: the website's nav icons + matching actions) in the dock, post actions, top bars and Back/Close. iPhone dock = native UITabBar platform view (Liquid Glass on iOS 26+, `GlassDock` in `AppDelegate.swift`, our icons sent as PNGs); Android keeps the Ortists dock. 58 tests pass, analyze: no errors (one older warning in create_post_screen).
- 2027-01-02 — Polish check against the owner's list: search opens profiles, website palette, optimistic comments/cart, custom sizes, response-time picker and transitions were already in (1da0b95). Added: last purple colours removed (order status, file chip, Inspiring reaction = website `--text-1`); Archivo bundled in `assets/fonts` (no `google_fonts`, no download at launch); Android build tools raised for Flutter 3.50 (Gradle 9.5.0, AGP 9.3.1, Kotlin 2.4.20). 57 tests pass, analyze clean.
- 2026-12-09 — Phases 4–7 built in one pass: create/edit/delete post (`features/create`), profiles + edit + follow lists + address form with Shiprocket pincode check (`features/profile`), gallery + cart + checkout + orders (`features/gallery`), hiring + commissions + project chat (`features/hiring`), notifications list + bell badge (`features/notifications`). Router wired; post detail has `BuyBlock`, edit button and artist → profile. `Post.fromJson` now unwraps `image_url` JSON arrays (multi-image posts showed broken images). Web: `/api/checkout/pay` also returns the public Razorpay `key`. Uploads derive the Supabase signed-upload URL from the public URL and send no `apikey`: check this first on a device. 40 tests pass; no new widget tests.
- 2026-12-09 — P2-9: app ran on a real phone (Redmi, Android 11) over wireless adb with `adb reverse tcp:3000` and `API_BASE_URL=http://localhost:3000`; user confirmed login and feed work.

- 2026-11-16 — P0-1: added `src/lib/apiAuth.ts` (`requireUser`, `viewerId`); 25 route handlers now use the signed-in user instead of client-sent ids, whitelist writable fields, and check ownership/participation. Curl: guest writes blocked, guest browsing still 200.
- 2026-11-16 — P0-3: migration `019_device_tokens.sql` (user must run it) + `POST/DELETE /api/devices`.
- 2026-11-16 — P1-1…P1-6: Flutter 3.47.6 project in `mobile/`, packages, theme tokens + buttons, dio client with Bearer interceptor and error mapping, bottom-tab router with placeholders, README. `flutter analyze` clean, 8 tests pass, debug APK builds.
- 2026-11-16 — Phase 3: `Post`/`Comment` models, `Reaction` list (mirrors `src/lib/reactions.ts`), `PostRepository`, feed (masonry, Latest/Popular, pull-to-refresh, paging with de-dupe), post detail (zoom, reactions with hold-to-pick, save, share to `ortist.art/feed/{id}`, follow, comments, related), search with debounce. 40 tests pass. The data layer was also run against the local API as a guest: 60 posts, detail, comments, search, agreements and profiles all parse.
- 2026-11-16 — Web (P0-10): signed-out calls to protected `/api/*` now get JSON 401 `Please sign in.` instead of a 404 page.
- 2026-11-16 — Phase 2: `AuthRepository` + `ClerkAuthRepository`, `sessionProvider` (profile sync + gates), login/sign-up/code screen, agreements and phone screens, router redirects, account tab with logout, `requireLogin` sheet. Models with freezed (`dart run build_runner build`). 25 tests pass, analyze clean, debug APK builds with the Clerk key. Device run not done (emulator would not boot).
- 2026-11-16 — Web: `/api/profiles` no longer returns `phone`/`settings`/`agreements_accepted_at` to anyone but the owner; added public `GET /api/agreements`.
- 2026-11-16 — P2-1: clerk_flutter researched; decisions recorded. Next: P2-2 (sign-up screen).
- 2026-11-16 — Created PRD.md and PROGRESS.md. Figma wireframes with brand colours: https://www.figma.com/design/SuQmCBh7381vjPBGrQpJun
- 2026-12-31 — Password-free login: "Log in with an email code" on the login screen (`AuthRepository.sendSignInCode` → Clerk `email_code` first factor, then the existing `verifySignInCode`), with "Send a new code". Needed because website accounts made with Google have no password, so app login was impossible. Widget test added; 41 tests pass. Google sign-in still blocked on Google Cloud OAuth clients (P2-3).
- 2026-12-31 — Likes only: `ReactionButton` is a plain heart toggle (no emoji picker, same as the website); old reactions count as a like. P2-10 forgot password: "Forgot password?" opens its own email page, then code + new password (Clerk `reset_password_email_code`), signed in after. P7-4 Settings (profile ⚙ menu → Settings): email, orders, address, five notification switches (`/api/settings` `notifs`, same keys as the website), log out, delete account (type DELETE). 44 tests pass, analyze clean.
- 2026-12-31 — Web: P0-9 `/api/signed-url` for private buckets now needs the caller to be on that project and the file to have been sent in that conversation. P0-8 was already fixed (`notify()` + `link` column). `notify()` now skips a notification whose switch is off in Settings (likes and comments now go through `notify()` too). Account deletion moved to `src/lib/accountDeletion.ts` (shared by admin and `DELETE /api/settings`): removes likes, saves, ratings, cart, addresses, devices too, and deletes the Clerk login on the server; the website signs out after.
- 2026-12-31 — Banner upload in Edit profile (3:1 preview, saved as `banner_url` with the form). Crop when posting: crop button on each photo (`image_cropper` 14.1.0, `UCropActivity` in the manifest); a cropped photo is re-prepared and re-uploaded. P7-3 deep links: Android intent filter for `https://ortist.art` + `www` on `/feed/` and `/u/`; trailing slashes are dropped and unknown links open the feed. Checked on the phone: `adb am start -d https://ortist.art/u/test/` opened the profile screen. Ratings (P6-6) not built: the website has no ratings UI, so it waits for a decision. Chat already polls every 5 s only while visible; typing/online would need realtime. 45 tests pass, analyze clean, debug APK builds.
- 2026-12-31 — Google sign-in: "Continue with Google" / "Sign up with Google" on the login screen. Android account picker (`google_sign_in` 7.2.0, `serverClientId` = Web client ID) → ID token → Clerk `idTokenSignIn(IdTokenProvider.google)` (signs up if new). Closing the picker is silent; config errors say so. Sign-out also signs out of Google. Debug key SHA-1 `08:84:96:A8:DD:80:BD:AA:0F:E8:79:3E:75:75:B9:F2:DC:D4:2E:7A` must be on the Android OAuth client; the release key needs adding later. `.env.local` now has `GOOGLE_WEB_CLIENT_ID`/`_SECRET`. 46 tests pass.
- 2026-12-31 — Google sign-in fixed and confirmed on the phone. Clerk answered `403 authorization_invalid` because the Google token had no nonce (Clerk rejects tokens it thinks it has seen, keyed by jti/nonce); the app now sets a fresh random nonce per attempt via `GoogleSignInPlatform.instance.init(...)` (google_sign_in only takes it at initialize). Clerk setup that is required: Google connection with custom credentials (Web client) + Android app on Native applications (package + SHA-256). Release builds need the release key added in both places.
- 2026-12-31 — First test APK for friends/clients: release build against the live Vercel site (`API_BASE_URL`/`SITE_URL` = ortists-chimans-projects-881b2a45.vercel.app, ortist.art is not live yet), Clerk dev key, signed with the debug key (so Google login works). `Env.siteUrl` is now overridable with `--dart-define=SITE_URL`. Checked on the phone: starts, loads live data, no crash.
- 2027-01-01 — Image zoom fixed: pinch on the post page fought with page scrolling, so tapping a picture now opens a full-screen viewer (`core/widgets/image_viewer.dart`): pinch, double-tap to zoom on the spot, drag when zoomed, swipe between a post’s pictures, "2 / 4" counter. Chat/brief pictures use the same viewer (`hiring_common.dart` re-exports it). Skeleton screens (`core/theme/skeleton.dart`, shimmer stops with reduced motion) replace the page spinners: feed, search, post detail (+ comments, related), profile (+ posts), followers, notifications, artists, commissions, project, chat, gallery, cart, orders, order detail, checkout, account, address, settings, create/edit post; artwork tiles shimmer while the picture downloads. 50 tests pass, analyze clean. New test APK: Downloads/Ortists-test-2027-01-01.apk (installed on the phone; it started without a crash, but the phone was locked so the screen was not checked).
- 2027-01-01 — Opening animation on cold start (`lib/app/splash.dart`, over the app via `MaterialApp.builder`, so the app loads underneath): the colour ring (`assets/images/ortists_ring.png`, the badge with its inner text removed) paints itself clockwise with a blurred glow in its own colours, "Ortists" writes itself left to right, a shine passes over, "ART & ARTISTS COMMUNITY" spreads in, then the logo zooms and fades into the app. 2.4 s total, tap to skip, one controller (no timers). Android launch screen is now plain #151515 (no white flash; Android 12+ system icon blanked via `values-v31`/`values-night-v31`). `OrtistsApp(splash: false)` turns it off. 53 tests pass, analyze clean. Test APK rebuilt (same file name).
- 2027-01-02 — Feedback round. Look matches the website redesign (`globals.css`/`DESIGN.md`): tokens rewritten (warm near-black #161513, off-white ink #EFE9DE for primary buttons/Follow/selected chips/dock +, gilt #C8A15F only for Buy now, prices, order progress; no purple gradient anywhere), Archivo for all text (Playfair removed), lighter weights (600 max), corners 2/10/14, neutral chat bubbles and switches, splash/launch background #161513, Razorpay header dark. Search: artist rows open the profile. Faster actions: comments appear at once (text returns to the box if it fails), Add to cart / remove update at once and undo on refusal (cart reload in background), no spinners on those. Pricing: "Add a custom size" per canvas shape (W × H + price, stored as `shape:WxH` in `size_prices`, removable; website keeps unknown keys) and the hire form offers those sizes. Response time: Hours/Days switch + preset numbers (saved as "Within N hours/days"; old free text read as nearest). Transitions: pages slide+fade (shared-axis style), tabs fade in with a slight rise, the chosen dock icon pops. Server: API functions run in Washington (iad1) while Supabase is near Mumbai — added `vercel.json` regions bom1 (takes effect on next deploy). UPI missing in Razorpay is an account setting (live keys, no method filter in code). 57 tests pass, analyze clean. APK: Downloads/Ortists-test-2027-01-02.apk (not installed: phone disconnected).
- 2027-01-02 — View on wall (like a shop's "view in your room"): the top of post detail is one square slider — the artwork's photos, then the artwork hung in 3 real rooms (no button, fewer steps; counter + dots, room slides say the room and whether the size is real; tap any slide for full screen) (`assets/rooms/*.jpg`, placement and wall width in `assets/rooms/rooms.json`, editable without code), drawn at its real size from the post's dimensions (in/cm/mm/ft/A-sizes; typical 30 in when missing) with a caption saying which. Post detail shows the artist's current name/handle/photo from their profile (old posts had saved a sign-up handle like `user_3Lr…`). Hire buttons are gilt like Buy now. Price row under Buy no longer overflows on narrow screens. UPI: Razorpay stopped UPI Collect in Android apps (28 Feb 2026); only intent (app list) shows, so the checkout no longer forces method=upi. 61 tests pass, analyze clean.
- 2027-01-02 — Hire form: removed swipe-to-close keyboard on the form after a OnePlus user reported the keyboard closing the instant Details was tapped (not reproducible on Redmi/Android 11; unconfirmed fix). 61 tests pass, analyze clean.
- 2027-01-02 — Hire form copy (app + website): "Commission" → "Custom artwork" (form heading, project title, project screen); new examples for Summary, Details, Intended use and References. Keyboard on Details re-checked on Redmi with the new build: stays open for tap, wobbly tap and after scrolling.
- 2027-01-02 — Project chat (app + website): a closed chat now says why — "This project is completed, so messaging is closed" / declined — instead of always "once the artist accepts your request" (messages sent while it was open stay visible). 62 tests pass.
- 2027-01-02 — Cart (app + website): Remove is now a red outlined pill with a bin icon (was a faint underlined link people missed).
- 2027-01-02 — Merged Rudra's app-polish (Archivo bundled, Ortists icons, iOS glass dock, floating Back on post page, openOnce navigation). Kept our room-photo slider (now rounded under the floating Back) and live artist row; removed his drawn-room WallPreview from the post page. Slides open from anywhere on the slide. Release lint check off (AGP 9.3 lint needs Java 21; this machine has 17). 65 tests pass, analyze clean, release APK builds.
