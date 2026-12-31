# v1.4.17 — UX, Networking & Stability Update (December 2026)

## New Features & Improvements
- **Cleaner chat AppBar & input bar** (#26): removed duplicate icons, added separate voice and video call buttons, floating input pill, and colored attachment icons.
- **Refined message bubbles** (#27, #35): top-corner bubble tail, subtle shadow, sender name inside group bubbles, inline timestamp for short messages, and overlapping reaction pill on the bubble edge.
- **Chat list & swipe actions** (#28, #29, #35): flat rows with indented dividers, tap-to-preview avatar dialog, rounded filter pills, and swipe actions (swipe right to pin/unpin, swipe left to mark unread/read).
- **Voice messages** (#37, #39): green send button, red recording indicator, swipe-left to cancel recording, sender avatar with mic badge, `1x / 1.5x / 2x` speed pill, and `audio/ogg; codecs=opus` MIME type for broad bridge compatibility.
- **True archiving without leaving** (#37): **Archive / Unarchive** in the chat menu (via `low_priority`) without leaving the room.
- **Fullscreen media preview & spoiler media (MSC4193)** (#37, #40): pinch-to-zoom fullscreen preview with caption bar before sending, plus option to send blurred spoiler images/videos.
- **Hardware video compression** (#58, #60): migrated to `light_compressor_v2` for fast, reliable video compression on modern Android devices with timeout and safe fallback, plus visible error reporting if an upload fails.
- **Improved group creation with invite list** (#40): select contacts directly via chips while creating a new group.
- **HTTP/3 (QUIC) & Android system proxy** (#41, #42): faster, more resilient networking on Android via `cronet_http` with safe fallback.
- **AMOLED pure black theme** (#50): **Pure black** mode now also makes the AppBar header, scaffold, and all surface containers true `#000000`.
- **Read receipts as avatars (optional)** (#52): new toggle under *Settings → Style* to display small user avatars as read receipts below messages.
- **Chat polish & safety** (#38, #46, #47): polished floating date chip, faster chat search (preserves results across tab switches), MSC4553 forwarded messages, location sharing warning in public/large groups, and smoother swipe-to-reply.
- **In-chat media gallery & infinite scroll** (#64, #84–#87): direct *Media, links & docs* entry in chat details, instant local-cache loading, chronological month sorting, server-side media filtering, and automatic infinite scroll.
- **Chat snooze & typo-tolerant search** (#72, #73): snooze chats with quick presets or a custom date/time, and fuzzy search that handles typos and accents.
- **Call in original app** (#72, #82, #83): call bridged contacts directly from chat — tries a direct WhatsApp voice call via Android Contacts first (falling back to the WhatsApp chat) or opens the Phone dialer.
- **Mark all chats as read & accept all invites** (#69, #76, #88): fast batched *Mark all as read* button in the chat list header and *Settings → Chat*, plus a one-tap *Accept all invitations* option under *Settings → Chat*.
- **Screen wake on incoming notifications** (#80, #81): briefly wakes the locked screen on Android when a notification arrives (including headless background pushes), while respecting Do Not Disturb.

## Bug Fixes & Maintenance
- **Message editing** (#63): editing sent messages now reliably updates and displays the edited content.
- **Bridge & group avatars** (#78, #79, #81): fixed missing profile photos on bridged DMs without ever leaking your own bridge avatar or random group member avatars onto chats without a photo, plus lightweight state loading for large groups and thumbnail-to-full fallback.
- **Android orientation stability** (#65–#67, #89–#93): locked portrait orientation with Android 16/17/18 compatibility opt-out so rotating the device never causes a black or distorted screen.
- **Play Store listing & icon** (#68, #70, #71, #74): automatic Play Store production releases, refreshed store mockups (`en-US` & `nl-NL`), and full-bleed Plusly app icon.
- **Account menu edit icon** (#56): fixed white-on-white edit icon in light theme.
- **Date separator (`Today`)** (#53): fixed reversed-list index bug that showed a `Today` separator above every newly sent message.
- **ReplyDisplay crash** (#51): fixed null-check crash when the timeline is reloading while replying or editing.
- **Unread badge at bottom right** (#45): unread counter and scroll-down button are now cleared immediately when sending a message or reaching the bottom.
- **In-app updater** (#44): recognizes all build-number offsets (`0` / `1000` / `2000`) to prevent false update notifications.
- **Message context menu** (#33, #34, #35, #43): long-press opens the full context menu again, removed duplicate *Report message*, added 6 default quick reactions, and moved *Delete* directly below *Reply*.
- **Archive** (#30, #31, #32): faster loading, fixed HTTP 414 error, and removed the top Archive banner from the chat list.
- **Localization & repo cleanup** (#36, #49): moved all new UI strings into `intl_en.arb` and `intl_nl.arb` (0 missing Dutch translations) and removed stray root files.

---

# Unreleased — Android toolchain-migratie (AGP 9 / Gradle 9)

## Toolchain & dependencies
- **AGP 8.11.1 → 9.1.1, Gradle 8.14 → 9.3.1** (Flutter 3.47.7-template-standaard).
- **Kotlin blijft 2.2.20** in legacy KGP-modus (`android.builtInKotlin=false`):
  meerdere plugins (o.a. flutter_web_auth_2) applyen nog zelf KGP, wat met
  built-in Kotlin hard faalt. Volledige migratie kan zodra die plugins bij zijn.
- `compileSdk` expliciet op **37** (API 37); Java/Kotlin target → 17.
- **flutter_foreground_task** 10.0.0 → 11.0.3 (built-in Kotlin, Flutter 3.44+).
- **flutter_local_notifications** 22.3.3 → 23.0.2 (vereist AGP 9.1.1 + compileSdk 37).
- **receive_sharing_intent** 1.8.1 → 1.9.0 (migrated naar built-in Kotlin, compileSdk 37).
- **desktop_drop** 0.7.0 → 0.8.4 (declareert zelf compileSdk; 0.9.x vereist cross_file 0.4).
- **flutter_keyboard_visibility** gepind op ^7.0.1 (forced; flutter_typeahead wil ^6.0.0
  die tegen android-31 is gebouwd en onder AGP 9 AAR-metadata eist >= 34).
- **flutter_openssl_crypto** verwijderd (nergens meer gebruikt, leverde een
  compileSdk-fout op onder AGP 9).
- **flutter_vodozemac 0.5.0 (vendored, third_party/)**: cargokit las
  `compileSdkVersion.substring(8)`, wat op de nieuwe SDK-naamgeving
  `android-37.0` "37.0" oplevert i.p.v. "37" en de build liet crashen.
  Gepatched met een regex; matrix-dart-sdk zit nog aan vodozemac ^0.5.0, dus
  een echte upgrade kan pas als matrix meegaat.
- **compileSdk van library-modules geforceerd naar 37** via root
  `build.gradle.kts` (AGP 9 weigert anders: libraries die tegen <34/<33 gebouwd
  zijn terwijl hun eigen dependencies >=34 eisen). Geforceerd in
  `subprojects`, dus ook toekomstige achterblijvende plugins werken.
- **Known issue: R8 is uitgeschakeld** (`minifyEnabled=false`). Onder AGP 9
  draait R8 alleen nog in full mode en loopt op deze dependency-graph
  consequent OOM (ook met 8 GB heap, `-dontoptimize`, `-dontobfuscate` en
  resource shrinking uit). Oplossingen: de graph slanker maken of R8 met
  beduidend meer heap draaien. Tot dan is de release APK/AAB niet gemified
  (Play levert nog steeds per-ABI/density splits).
- NDK bewust op r27 gelaten: plugins waarschuwen dat ze r28 willen, maar
  r27 bouwt en draait (16KB page size) — geen reden om het geverifieerde pad te wijzigen.
- CI: ongewijzigd (release draait daar met minify uit).

## Per-chat achtergrond
- Per gesprek een eigen chatachtergrond: chatmenu (⋯) → **Chatachtergrond**.
  Keuze uit Standaard (globale instelling), Geen, of een van de ingebouwde
  achtergronden. Opgeslagen per roomId op het apparaat; een eigen foto
  blijft globaal en wordt door een per-chat keuze overruled.
- Achtergronden zijn nu duidelijk zichtbaar (veel sterkere kleuren en
  patronen dan voorheen — ze waren nauwelijks van elkaar te onderscheiden)
  en een keuze wordt direct live toegepast in de chat, zonder dat je de
  chat opnieuw hoeft te openen (de chat-achtergrond luistert nu naar de
  instellingen).
- Eigen foto óók per gesprek: kies bij Chatachtergrond → "Eigen foto" en
  kies een afbeelding; die foto geldt alleen voor dat gesprek (de
  wereldwijde eigen foto blijft ongemoeid).
- High-res foto's nu werkend als eigen foto: unieke bestandsnaam bij elke
  wissel (anders serveerde de image-cache de oude foto) en decode op
  ~1440px breed in plaats van volledig, zodat grote foto's niet meer
  stuklopen/niet zichtbaar zijn.
- Eigen foto weer zichtbaar: de wallpaper-opacity stond op 0.5 met daarboven
  nog eens 60% zwart, waardoor de foto vrijwel verdwenen was. Nu default op
  0.9 (bestaande 0.5-gebruikers worden eenmalig gemigreerd) en de dim is
  volledig weg. Blur en opacity blijven handmatig regelbaar in Weergave.

# Plusly v1.4.17+25595 (2026-11-14)

_Everything released since v1.4.17+23515 (25592–25595). 25592 fixed `dynamic_color`; 25593 shipped the batch-1 dependency upgrades (Play Store); 25595 shipped batch 2 plus fixes._

## Chat & WhatsApp look
- **Bubble tails** — shown only on the last bubble of a same-sender run; adjacent bubbles now get flush corners on the tail side.
- **Grouping** — consecutive messages from the same sender render as one visual block.
- **Denser spacing** — 1 px within a run, 8 px between runs (was 2/12); the day pill (“Vandaag”) is slimmer and more subtle.
- **Day separators** above each day's messages.
- **WhatsApp-green own bubble** as an opt-in setting (`whatsAppGreenOwnBubble`, off by default; Material You stays the default). Green unread badge on the chat list.
- **Unread separator** — divider line + counter above the first unread message, with a badge on the scroll-to-bottom button. The counter now derives from your own **read receipts** instead of `m.fully_read` (which lagged behind — "4 unread" with 0 actual), and it is a **snapshot taken when the chat opens**, so messages that arrive while you are reading no longer bump the counter.
- **Emoji reactions no longer overlap the avatar** — they sit right of the avatar/spacer.
- **Deleted messages stay readable** — the original text is cached locally (max 2000 messages / 14 days) before redaction, so a redacted message still shows what was written.
- **Multi-select & copy** — tapping a message adds it to the selection; copy actions in the selection bar no longer prepend the sender name. "Jij:" prefix only on other senders' messages.
- **Selection UX** — tap-to-select, multi-select entry points.
- Smaller UI polish: timestamp no longer clipped in the bubble, more text room in the input field, clock in the chat header, consistent WhatsApp-like density.

## Bridges & media
- **MSC4274 galleries** — multiple media files in one message; galleries disabled for bridges (they break on them).
- Bridge detection with diagnostics + a network-filter toggle in settings; LinkedIn bridge with its own icon; (WA) marker removed from message previews.
- **Video uploads capped at 30 MB**, sent via the `dataSync` foreground service.
- **Contact sharing like WhatsApp** — share a contact from your own phonebook, or as a Matrix contact.
- Live location sharing removed (unreliable).
- Floating date chip while scrolling; Extera Next swipe-to-reply (touch only, with haptics).

## Notifications & push
- One heads-up per message instead of one per push; no more notification floods on push bursts.
- Message content visible on the lock screen; push failures are surfaced in diagnostics instead of failing silently.
- The stray foreground-service notification is gone; it only appears on a slow cold start; the push service keeps its own watchdog.

## Dependencies & build
- `dynamic_color` 1.8.0 (yanked) → 2.1.0; the `dependency_overrides` entry is gone.
- Massive upgrade batch: go_router 18.1.x, flutter_foreground_task **kept at 10.x** (11 requires a Kotlin/toolchain migration — deliberately not taken), file_picker 13, flutter_local_notifications 22.3.3 (23 requires AGP 9), emojis 3.2, pro_image_editor 14, native_imaging 2, chewie, share_plus, device_info_plus, package_info_plus, badges 4, app_settings 9, latlong2 — ~128 packages in batch 1 alone.
- **Build-breaking migrations done:** emojis 3 skin-tone handling moved to `modifiable` + `newSkin()`; pro_image_editor v14 API; file_picker 13 API (`pickFile`/`pickFiles`, new `saveFile`).
- `receive_sharing_intent` pinned to 1.8.1 (1.9.0 demands `compileSdk` 37; CI SDK is 36).
- Analyzer clean; **338 tests green**; debug APK builds locally; release via CI.
- **CI/release restored** — Play Store deploy works again (fastlane Gemfile path); the release job failed transiently on GitHub HTTP 500; v25593 was re-released manually from CI artifacts.

## Internal refactor
- Read-marker / unread-count logic extracted from `chat.dart` into a `ChatReadMarker` mixin (chat.dart ~220 lines lighter).
- `build_log.txt` and other junk removed from the repo; `.gitignore` tidied.

---

# Plusly v1.4.17+23515

## Push-notificaties
- **Stabiele notificaties bij pushes** — 6 kleine afwijkingen hersteld: volgorde foreground-check / push-rule filter / badge, titel/body die de conversation view overschreven, MessagingStyle-eigenaar (nu lokale gebruiker), actieknoppen alleen bij bericht-types, mute semantic action en `client_name` schrijven/vergelijken.
- **Geen dubbele meldingen meer** — fallback-notificatie (`openAppToReadMessages`) verwijderd waar die dubbelde met MessagingStyle, en duplicate-check in `MessagingStyle` gefixt (`notificationBody`-scope en null-safety).
- **Geen crash op koude start** — `PushruleEvaluator.match` crasht bij `userID == null` (Null check operator); nu gewrapt met `if (userID == null) skip` + try/catch met fallback `notify=true` en logging.
- **Filtering correct** — eigen Matrix-berichten en events zonder room-context worden stil onderdrukt i.p.v. als fallback te tonen.
- **Foreground-service stabiel** — rollback `flutter_foreground_task` 11.x → 10.x tegen regressie van de “Berichten laden”-placeholder; watchdog en `reconcileOnForegroundStart` blijven actief.

## Geplande berichten
- **Nieuw:** `/schedule` en “Gepland verzenden” via attach-menu met datum/tijd-picker, emoji-veilige input, WorkManager/storage en lijst met annuleren.
- Meerdere fixes: clear persisted draft na plannen, aggressive init flush verwijderd (voorkwam onterechte logout), WorkManager-isolate gedropt i.v.m. SQLite-lock, fallback non-blocking bij foreground.

## Theming
- **Custom accent color picker** (HSV + hex + L10n) in appearance settings.

## Dependencies & Build
- Flutter 3.47.7 behouden; `dynamic_color` 1.8.1→2.1.0 (Kotlin 2.x compat), daarna pins voor Dart 3.10 compat; `receive_sharing_intent` 1.8.1; `unifiedpush` 6.1.0 / `unifiedpush_android` 3.1.1; Gradle 8.14, AGP 8.11.1, Kotlin 2.2.20 voor CI.

## Store-teksten
- Play Store en-US/nl-NL: “100 seats interne test”-framing verwijderd; korte omschrijvingen nu met keywords *Matrix, WhatsApp & Telegram bridges, multi-account, scheduling*.

---

# Plusly v1.4.17+23497

## Dependencies
- **Upgraded Flutter to 3.47.7 (Dart 3.13.5).** The previous version was
  3.41.9 / Dart 3.11.5. This unlocks newer package versions that require
  Dart 3.12+ and brings the latest engine, tooling and platform fixes.
- **Major dependency upgrades across the board.** 189 packages updated via
  `flutter pub upgrade`, including:
  - `flutter_foreground_task` 10.0.0 → 11.0.3 — adds Kotlin Gradle Plugin
    (KGP) migration and Swift Package Manager support; resolves long-standing
    foreground-service reliability issues on Android.
  - `flutter_new_badger` 1.1.1 → 2.0.0 — app-icon badge support refreshed.
  - `record` 6.2.1 → 7.1.2 — audio recording API updated (required
    `record_linux` override bump to ^2.1.3 for compatibility).
  - `flutter_secure_storage` 10.0.0 → 11.2.0 — improved platform backends.
  - `flutter_webrtc` 1.4.1 → 1.6.2 — WebRTC stability and feature updates.
  - `go_router` 17.1.0 → 18.1.0 — routing fixes and improvements.
  - `permission_handler` 12.0.1 → 13.0.2 — Android 14/15 permission handling.
  - `share_plus` 12.0.1 → 14.x — share sheet updates.
  - `image` 4.8.0 → 4.12.0 — image processing improvements.
  - `wakelock_plus` 1.4.0 → 1.8.1 — wake-lock reliability.
- **API breaking changes resolved** (20 compile errors fixed):
  - `PowerLevel` is now an extension type wrapping `int`. All comparisons
    now use `.level` (e.g. `powerLevel.level >= 100`). Affected: chat
    member lists, participant items, member action menus, and chat
    forwarding dialogs.
  - `reportEvent()` no longer accepts a `score` parameter in the Matrix
    SDK. The offensiveness-level prompt was removed from the report flow;
    reports now send only the reason text.
  - `joinRoom()` parameter renamed `serverName` → `via` (3 call sites in
    URL launcher updated).
  - `MatrixLocals.unknownEvent()` now takes `(senderName, typeKey)` instead
    of just `(typeKey)` — localized unknown-event messages now show the
    actual sender name.

## Notifications
- **Fixed missing `notificationDismissed` case** in the notification tap
  handler. `flutter_local_notifications` v22 added this enum value; the
  switch is now exhaustive.
- **Screen wakes on push notifications.** `fullScreenIntent: true` is set
  on message notifications, and `requestFullScreenIntentPermission()` is
  called at initialisation — Android 14+ requires explicit user approval
  for full-screen intents, without which the screen stays off.
- **Eliminated the persistent "Berichten laden" (Loading messages)
  notification.** Root cause was a foreground service started before
  client initialisation that was only stopped in a `finally` block — if
  initialisation hung or the process was killed, the service (and its
  notification) stayed forever. Two safety nets now prevent this:
  - A 30-second watchdog timer that force-stops the service if the push
    pipeline doesn't complete in time.
  - `reconcileOnForegroundStart()` — called immediately on foreground
    entry, before heavy initialisation — detects and stops any stale
    service left over from a previous lifecycle.

## Chat
- **Blue read receipts (WhatsApp-style).** Read messages now show a blue
  double-tick (`readReceiptBlue` from the theme) instead of hardcoded
  green. Sending (clock) and error (warning) states keep their own icons
  and colors. Applies to all three message bubble layouts (modern,
  default, legacy).
- **Refreshed chat UI contrast and typography.** 60% black dim-overlay
  over the wallpaper for readability; status line truncates with ellipsis
  instead of marquee; fixed WhatsApp-style dark-theme bubble colors
  (`#005C53` outgoing, `#1E2225` incoming); capsule-shaped input field
  with `#005C53` accent send button; semi-transparent timestamp overlay
  on image bubbles.
- **Send button redesigned** to a ton-sur-ton circular style: teal
  background (`#1B6E64`-ish) with darker teal icon (`#0F3D37`-ish),
  `Icons.send_rounded`, circular splash feedback.

## Chat List
- **Fixed tab bar jumping to the left.** The scrollable tab bar
  (`All`, `Unread`, `Groups`, `Pinned`, `Favorites`) rebuilt and
  re-animated on every state change, causing it to snap back to the
  start. The tab controller is now reused, unnecessary rebuilds are
  reduced, and a `PageStorageKey` preserves the tab index across
  rebuilds.

## Code Quality
- **All tests green: 183/183 pass.** Previously 2 tests failed in
  `read_receipt_blue_test.dart` due to hardcoded colors — now fixed.
- **Reduced `flutter analyze` warnings from 59 to 50.** Removed unused
  imports, dead code, unnecessary null-checks, and unused variables in:
  `sync_debugger.dart`, `llm_service.dart`, `timeline_cache.dart`,
  `new_private_chat_view.dart`, `notifications_view.dart`,
  `bridge_utils.dart`, `favorites_page.dart`, and test files.
- **Removed duplicate CI workflow** (`.github/workflows/build-release.yml`
  was a duplicate of `main_deploy.yml`).

## Matrix SDK
- **Evaluated the ExteraApp matrix-dart-sdk fork** (v8.1.0 + 50 commits
  ahead of upstream). The fork adds security-incident tracking, SSSS
  wipe, and key-rotation detection not yet in upstream v14. Migration to
  upstream v14 is planned as a separate project (requires API migration
  and sqlite3 v2→v3 upgrade). The fork remains active for now.

## Infrastructure
- **CI/CD pipeline verified.** GitHub Actions builds and publishes
  releases automatically on push to `main`. Latest release:
  v1.4.17+23497.

---

# Plusly v1.4.17+23437

## Notifications
- **Rewrote the push pipeline so notifications survive a cold start.** Android
  can tear down a headless process while a push is still being handled — the
  distributor logs the message as delivered, but the app processes nothing and
  dies quietly. A foreground service now starts *before* the Matrix clients are
  initialised, so the entire cold-start window is protected rather than only its
  tail. A missing lifecycle state is also treated as a cold start; previously
  that case was never detected at all and night-time pushes were silently lost.
- **Notification content and ordering now match the reference behaviour.**
  Six separate deviations were corrected: the order in which the foreground
  check, the push-rule filter and the badge are evaluated; title/body being sent
  separately on Android (which overwrote the conversation view and broke message
  stacking); the MessagingStyle owner being the sender instead of the local
  user; action buttons appearing on event types where "Reply" has no meaning;
  the mute action missing its semantic action; and the pusher's `client_name`
  not being written and compared.
- **Fixed push re-registration after re-login.** A stale client could report
  `endpoint=saved` while registration had in fact failed, which blocked a forced
  re-setup — so the new session never registered and push failed silently. The
  registration flow is now the shared one instead of hand-rolled bookkeeping.
- **Restored the push diagnostic log**, which had been lost during an earlier
  rollback. It merges its in-memory buffer with what is on disk before writing,
  so a screen copied after a restart still shows the earlier history. Without it
  a delivered-but-unprocessed push was indistinguishable from one never sent.
- **Fixed a false `registered=false`** in the status screen. A migration wrote
  the default value into the per-client key whenever the global key was absent,
  so the flag reported failure while push was working. The flag is diagnostic
  only and never gated behaviour, but it made every dump misleading.

## Chat
- **Location sharing renders a real map again.** Two independent faults: a
  "compact" pass had shrunk the card to a flat strip by dropping the aspect-ratio
  wrapper while halving its height, and underneath that the card collapsed to a
  single pixel because the map widget cannot answer the intrinsic-width query
  that the chat bubble issues. Both are fixed; the card is square and tappable
  in every context.
- **Font size now scales across the whole app**, not just the chat. The setting
  under Settings → Style previously applied to chat messages only, so the rest
  of the interface stayed the same size and the setting looked half-applied. It
  now scales Settings, lists, dialogs and buttons too, and changing it takes
  effect immediately without a restart.
- **Quick reactions** — tap and hold a message for an inline reaction bar.
- **"New messages" divider** shown at the last-read message.
- **Read-state ticks** — two green ticks for read, one orange tick for sent.
- **Swiping a message** now opens the reply composer.

## Removed
- **"Send later" has been removed.** Scheduled messages were unreliable on
  several counts: the server-side route sent the message immediately instead of
  deferring it, the local fallback fired for messages still in the future, and
  cancelling failed on every server. The server-side route also skipped
  end-to-end encryption for encrypted rooms, which is not patchable without
  rebuilding the SDK's encryption on a raw request. The feature is gone rather
  than half-working.

## Build System
- **Release tags now point at the commit the APK was actually built from.** The
  release step attached the tag to the branch tip at publication time, which
  happens well after the build starts — so a tag could name newer code than the
  binary it labelled, making release verification meaningless. The tag is now
  pinned to the built commit and verified against the remote before publishing.

## Known Issues
- The cold-start fix is verified in code and covered by tests, but has not yet
  been confirmed on a device over a full night cycle.
- Smart reply suggestions were evaluated and withdrawn; Dutch output quality was
  not good enough to ship.

---

# Plusly v1.4.17

## Chat & Berichten
- **Verstuurde foto's verschijnen nu direct in de tijdlijn** — voorheen verscheen
  een verstuurde afbeelding pas in de chat nadat je die opnieuw opende. De
  tijdlijn ververscht nu bij het verzenden, via een post-frame `updateView`.
- **Chat-UI herontworpen (WhatsApp-dichtheid)**
  - Bubbels maximaal 75% van de schermbreedte, met strakkere groepeer-marges van
    2px/8px.
  - Inkomende berichten tonen een avatar-goot; uitgaande berichten staan rechts
    uitgelijnd.
  - Afbeeldingen lopen van rand tot rand in de bubbel; tijdstempels staan inline
    rechtsonder bij het laatste bericht van een reeks.
  - Uniforme Material-bubbel met een harde linker-/rechterbovenhoek bij het
    eerste bericht van een groep (staart), elders afgerond.

## In-app-updater
- **Fatale crash bij het installeren van een APK-update verholpen** — de
  installatiestap gooide een niet-afgevangen `Exception` (permission denied /
  `OpenFile`-fout) op het scherm met 100% download. Fouten worden nu opgevangen
  en als SnackBar getoond.
- **`REQUEST_INSTALL_PACKAGES` gedeclareerd** in `AndroidManifest.xml`, zodat de
  in-app-updater daadwerkelijk installatierechten kan aanvragen.
- **Fijnmazige terugval bij installatierechten** — als de gebruiker de rechten
  weigert, opent een SnackBar de systeempagina "Onbekende apps installeren" voor
  Plusly, zodat diegene het kan aanzetten en het opnieuw kan proberen.
- **Betrouwbare update-detectie** — de GHA schrijft `plusly-version.txt` en de
  release-tag nu met dezelfde `+2000`-offset die de gebouwde APK rapporteert,
  zodat "Controleren op updates" niet langer onterecht "al de nieuwste" meldt.

## Buildsysteem
- **Android Jetifier uitgeschakeld** (`android.enableJetifier=false`) — die
  dwong een `JetifyTransform` af op de Flutter native-lib JAR's, waardoor de
  GHA-runner een OOM kreeg (`Java heap space` in `mergeReleaseNativeLibs`).
  Heap verhoogd naar `-Xmx4g`.
- Split-per-ABI APK's (arm64-v8a, armeabi-v7a) en AAB-builds zijn nu stabiel.

---

# Plusly v1.4.9 — UnifiedPush Edition

## Breaking changes
- **Firebase Cloud Messaging verwijderd** — Plusly gebruikt nu alleen UnifiedPush (SunUP)
- Alle FCM-code is opgeruimd: `firebase_push_provider.dart`, `FcmPushService.kt`, `fcm_shared_isolate` weg
- `google-services.json` niet langer nodig (Firebase-account niet meer vereist)

## Nieuwe functies
- **Alleen UnifiedPush (UP)** — stabiele pushnotificaties via SunUP
- **Gesplitste APK's** — aparte downloads voor 32-bit (armeabi-v7a), 64-bit (arm64-v8a), x86_64
- **AAB** voor de Play Store blijft beschikbaar

## Opgeloste fouten
- `UnifiedPush.unregister()` — positional parameter gefixt (was een named param, crashte op runtime)
- Background handler `Firebase.initializeApp()` toegevoegd voor background-isolates
- "Nieuw Push Systeem"-toggle verwijderd uit de instellingen (overbodig — alles is UP)
- `useFirebase`-feature flag toegevoegd (default false) op de main-branch
- CI: `cancel-in-progress: false` — builds worden niet meer halverwege afgebroken
- CI: `flutter pub get` vóór asset-generatie — dependency-resolving gefixt
- CI: Flutter 3.27.0 → 3.41.9 — verouderde Flutter-versie opgelost
- CI: auto bump patch + buildnummer met `[skip ci]`
- CI: Play Store-deploy optioneel (alleen als het secret bestaat)

## Buildsysteem
- **Split-per-abi**: 3 aparte APK-builds i.p.v. 1 fat APK (~130MB → ~45MB elk)
- **Signing**: nieuwe keystore gegenereerd, consistent in GitHub-secrets
- **CI volledig herschreven**: stabielere workflows, minder failures
- `versions.env` opgeschoond (geen commentaarregels die GITHUB_ENV breken)

---

# Plusly v1.4.1

## Nieuwe functies
- **Sync-debugscherm**: nieuw probleemoplossingsscherm voor sync- en pushproblemen, met realtime logging
- **Betere thumbnails**: verhoogd van 128x128 naar 800x600 voor duidelijkere afbeeldingen

## Verbeteringen
- **APK-downloads**: "Controleren op updates" detecteert nu goed of er een APK beschikbaar is
- **Foutafhandeling bij downloads**: betere foutafhandeling met logging en terugval, om crashes met een leeg scherm te voorkomen
- **Geplande berichten**: gefixt om dubbele verzending te voorkomen; de invoerbalk wordt leeggemaakt na het plannen
- **Windows-build**: workflow_dispatch-trigger toegevoegd voor handmatige builds

## Opgeloste fouten
- Compileerfouten in sync_debugger.dart gefixt (RoomsUpdate join is Map, geen List)
- playstore-vNNN-tags waren altijd nieuwer dan semver-versies — gefixt
- Versievergelijking voor semantische versus build-tag-releases gefixt
- Incompatibiliteit van material_design_icons_flutter met Flutter 3.41+ gefixt
- AAB-downloads en release-URL-afhandeling gefixt
- Null-check op context vóór toegang tot .mounted gefixt

## Buildsysteem
- Ruby/Fastlane-setup draait nu vóór de Play Store-versiecheck
- Automatische release-creatie uitgeschakeld in overbodige build-workflows
- jarsigner vervangt apksigner voor betrouwbaardere APK-ondertekening
- Flutter bijgewerkt naar 3.41.9
- REQUEST_INSTALL_PACKAGES-recht toegevoegd voor APK-installatie

---

# Plusly v1.4.0

## Nieuwe functies
- **Live locatie delen**: deel je live locatie met een time-outkeuze (5m, 15m, 30m, 1u) via MSC3489
- **Geplande berichten**: plan berichten om later te versturen, met bescherming tegen dubbele verzending

## UI/UX-verbeteringen
- **Onderste navigatiebalk**: herontworpen met Plusly-teal (#49AFC2), 30% grotere iconen, geoptimaliseerde opacity
- **Naam van de afzender in de chatlijst**: het berichtvoorbeeld toont nu de afzender
- **Bericht kopiëren**: terug in het contextmenu van berichten

## Opgeloste fouten
- Versievergelijking voor playstore-N- en playstore-vNNN-tagformaten gefixt
- playstore-tags waren altijd nieuwer dan +-buildtags — gefixt
- "Controleren op updates" draaide altijd in debug-modus — gefixt

## Buildsysteem
- Dynamische versietagging in main_deploy.yml
- Ondersteuning voor zowel debug- als release-APK-builds
- Betere keystore-afhandeling in de release-workflow

---

# Plusly v1.3.0

## Nieuwe functies
- **Favorieten**: bewaar berichten als favoriet, met een eigen tabblad
- **Play Store AAB-builds**: App Bundle-ondersteuning voor Play Store-uploads

## Verbeteringen
- **Optimalisatie van de berichtwidget**: gebruikerscache toegevoegd om onnodige FutureBuilder-rebuilds te voorkomen
- Betere chat-scrollprestaties door minder widget-rebuilds

## UI/UX
- Onderste navigatiebalk met Plusly-teal branding (#49AFC2)
- Consistentere theming door de hele app

---

# Plusly v1.2.5

## Opgeloste fouten
- Compileerfouten in de updatecheck gefixt — schone code
- isNewerVersion gefixt: vergelijk buildnummers alleen als de huidige een +suffix heeft
- material_design_icons_flutter uitgeschakeld (incompatibel met Flutter 3.41+)

---

# Plusly v1.2.4

## Opgeloste fouten
- Updatecheck gefixt — flag resetten vóór het controleren

---

# Plusly v1.2.3

## Nieuwe functies
- **Favorieten**: favorieten toevoegen en verwijderen, alle favoriete berichten bekijken
- **Eén FAB**: één uniforme floating action button door de hele app

---

# Plusly v1.1.5

## Nieuwe functies
- **Favorieten**: berichten opslaan als favoriet vanuit het contextmenu