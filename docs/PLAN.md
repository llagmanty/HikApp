# HikApp v2 plan

Owner: Miguel Serna · Agreed: 19 Dec 2026 · Branch: `v2`

## What HikApp is

A private, no-account tracker for hikes and walks on iPhone and Apple Watch. You open it, tap Start, walk, and tap Stop. Everything stays on your phone.

## Privacy rules (non-negotiable)

- No login, no account, no sign-up, no onboarding forms.
- No analytics, crash reporters, ad SDKs or any third-party SDK.
- No iCloud or CloudKit sync. History lives only on the device.
- Network calls go only to Apple: WeatherKit (current weather for the current location, and since 20 Dec 2026 the hourly forecast at 25 points within about 15 km of you for the precipitation map, at most every 30 minutes; Miguel chose this over a radar service) and, since 20 Dec 2026 (Miguel approved), Apple Maps' nearby search for trails and parks and the place card for one you tap. Also since 20 Dec 2026 (Miguel approved), open government trail data from the Ontario Trail Network (Land Information Ontario) and Parks Canada: nearby trail names and lengths when the Trails nearby list or a trail's card opens (the card added by Miguel the same evening), a trail's route, simplified and in memory only, when you open its details (for the path preview; Miguel, same evening), and its full route to keep only when you tap Download. All of these send only a place or a trail ID, never an account or anything stored in HikApp. Nothing else leaves the phone.
- Apple Health is used only with the user's permission. HikApp reads heart rate and active calories, and saves each session as a workout with its route.
- The user can delete any session, or all data, from inside the app.
- App Store privacy label target: **Data Not Collected**.

## Decisions

| Topic | Decision |
|---|---|
| History | Saved on the phone (SwiftData, no CloudKit). Each session can be deleted. |
| Hike vs walk | One tracker. On the summary the user tags the session **Hike** or **Walk** (default: Hike). The tag sets the Health workout type (`.hiking` / `.walking`). |
| Apple Health | Read heart rate and active calories. Save each session as a workout with its GPS route. |
| Apple Watch | A watchOS app to start, pause and stop, showing time, distance and heart rate. |
| Locked phone | Keep tracking in the background. No Live Activity or spoken updates in v1. |
| Weather | Keep the weather chip (WeatherKit), on by default. |
| Extras in v1 | Totals and stats (week and month); km or miles setting. |
| Not in v1 | Photos on the route, GPX export, Live Activity, spoken updates. Photos come later. |
| Appearance | Dark-first, map-first, glass panels; also supports light mode (follows the system). |
| Minimum OS | iOS 26 and watchOS 26 (Liquid Glass, SwiftData, HealthKit workout sessions on iPhone). |
| Release | Free on the App Store, through TestFlight first. |
| License | MIT (already in the repo). |
| Health workout (Phase 3) | During a session HikApp reads heart rate and active calories live. The workout (with route, distance and calories) is written to Health only when the user taps **Save** on the summary, using `HKWorkoutBuilder`, so it gets the Hike/Walk type chosen there and **Discard** leaves nothing in Health. Deleting a session in HikApp does not delete the Health workout; the confirmation says so. Settings has an Apple Health switch (on by default; Health still asks for permission). The live `HKWorkoutSession` is used with the Watch in Phase 6. |
| Stats, units and settings (Phase 4) | Units: Automatic (follows the iPhone's region; imperial only where the region uses US units), Metric or Imperial; applies to distance, elevation, speed, temperature and the chart. Stats shows the week (starting on the region's first weekday) or month with totals and distance per day, with arrows to earlier periods. Home shows the privacy line until the first save, then a "This week" card that opens Stats. Turning Weather off clears it and stops all network requests. **Delete all data** removes every saved session and any unfinished session; settings and Health workouts stay. |
| Design pass (Phase 5) | Island pill at the top of the active session (compact: time and distance; tap to open pace, elevation gain, steps, heart rate, calories and temperature; folds back after 6 seconds; fades instead with Reduce Motion). Glass control bar with Pause/Resume and a red hold-to-finish button. Every map is muted with no places of interest, and the route is an accent line with a soft glow; a re-centre button appears when the user moves the map. Summary and detail group stats into Overview, Elevation, Speed and Body. Near-black (#0A0B0D) background and #17191D cards in dark mode. The welcome screen shows on first launch only (HIG: no splash screen on every launch). The Start button says **Start**, since the session is tagged Hike or Walk at the end. Max speed is never shown below the average speed. |
| Reference styling (Phase 5, second pass) | Miguel shared 13 references (Tesar map and panels, a farming dashboard, a globe, two palettes with topography; in `docs/design/`). Applied: the two palettes, light numerals with sentence-case labels, Tesar-style bottom panels on Home and the active session (round Pause/Resume, elevation profile), dimmed satellite maps in dark mode with mono tags and km markers, the summary laid out as headline cards, an elevation chart with a dotted highest-point line, and a details list. Home buttons are a rail of small square buttons, with the weather as one sentence in a pill at the top. The topographic background is drawn by the project (not copied from the reference). |
| Map style | Satellite 3D terrain (Apple Maps hybrid imagery with realistic elevation) is the default map everywhere, in light and dark mode, with a dark green wash (strong in dark mode, light in light mode) so the route stands out. Settings › Map can switch to Standard (the muted map). |
| Recording controls | The bottom panel is see-through: a light blur of the map (ultra-thin material at 84%) with a faint palette tint (18% dark, 14% light). Pause/Resume and Stop are matching round icon buttons (porcelain or deep green, and red). Stop still has to be held for 1.2 s; a ring fills around it, the panel says "Keep holding to finish", and a short tap shows "Hold the stop button to finish". |
| Map overlays | Everything floating over a map (island, recording panel, re-centre and rail buttons, weather pill, Home panel) uses one see-through surface: a light blur, a faint palette tint and a hairline edge. Over satellite imagery these overlays use the dark palette in both light and dark mode, because the imagery is dark and light text-on-glass would not be readable; over the standard map they follow the phone's appearance. |
| Dashboard detail (farming reference) | Glass surfaces get a soft top-left highlight and an edge that is brighter at the top. Pale lime (#CFE39A dark, #5E7A2E light) marks live data: chart lines with a glowing end dot, today's bar, the pace in the island, the Recording chip. Status chips (Recording in lime, Paused in amber) and small grey details ("GPS · Strong" from the fix accuracy). Labels are italic. The weather is a strip of three readings: temperature and condition, wind and direction, humidity. The island's compact form is a round activity badge with the time and an italic line of distance and pace. Home's week panel has an ↗ to Stats. |
| Stats (farming reference) | Stats opens with a Distance card in the style of "Live Yield Volume": a large number with the decimals muted, one column per day (lime with a glow when there was a session) and last period's distance as small dashes. Below it, "Compared with last week/month" in the style of "Irrigation Offset": a signed headline and a table of this period, last period and change for distance, moving time, climbed and sessions (increases in lime, decreases in amber). |
| Launch and start screen | **Changed (Miguel):** a start screen shows on every launch, not only the first. Its background is a slow 3D satellite orbit of the best-known sight in the biggest city within 150 km of where the app was last used (the nearest listed city if none is that close); first-time users, and anyone without a last place, see the CN Tower in Toronto. The list of about 70 cities and sights is built into the app, so choosing one needs no place search or geocoding; only the map imagery loads, as on every map. The last place is rounded to about 1 km and kept on the phone. A glass label with a lime pin names the city. Every launch: the app's hiker (the SF Symbol figure.hiking, unchanged above the hips) in a round glass badge, walking: its legs are redrawn in the symbol's shape and width and swing and bend at the knee, with the symbol's gap in front of the near leg; the body rises and dips so one foot is always on the ground; one stride every 1.1 s (a mid-stride pose with Reduce Motion; no floor line), the title, "Leave no trace." in italic lime, a trail that fills in lime as the timer. First launch adds the panel of promises; later launches say "Welcome back". **Changed (Miguel, Dec 20):** it runs about 30 seconds on every launch (was 4 and 3), turning 1° a second so the sight stays in the middle of the screen (**changed, Miguel Dec 20:** one smooth, frame-by-frame turn with keyframes every half degree, instead of one-second steps that paused and jumped), and the camera frames the whole sight between the city label and the badge (the CN Tower is aimed where Apple's 3D model stands). Tap anywhere to skip; it never shows while a session is recording. Over satellite imagery it uses the dark palette in both modes, so the launch screen is the plain dark background (#0B1514) with no text or logo. |
| Home map (Dec 20) | **Changed (Miguel):** the map behind Home can be explored like Maps: drag to move in any direction, pinch to zoom (150 m to 400 km), two fingers to turn, and two fingers up and down to tilt the 3D view. It follows your location until you move it; then a Re-centre button appears above the panel on the right (the same button and place as on the recording screen) and flies back to the starting 3D view, and a compass appears under the weather once the map is turned (tap it for north). The fades and panels stay on top; nothing else on Home changed. |
| Trails to choose from (Dec 20) | **Miguel chose options 1 and 2.** Option 1, done: Apple Maps trails, parks and national parks show on the Home map and can be tapped for Apple's place card; a **Trails nearby** button (hiker icon, top of the rail) lists Trails or Parks within 20 km, nearest first, and picking one flies the map there and opens its card. Option 2, done (changed the same day): **nothing is bundled or pre-downloaded.** Trails nearby lists Apple Maps trails, then open data trails within 20 km (Ontario Trail Network, hiking uses only; Parks Canada) with length and distance. Opening one shows its details and **Download Trail**; only then is its route fetched and saved on the iPhone (Application Support/Trails, complete file protection), so it works later with no connection. A **Saved** tab lists downloads; showing one draws it on the Home map as a thin bright line with a soft glow (Miguel, Dec 20: like a field outline on satellite imagery) and a small banner. Delete All Data removes downloads too. Credits in Settings › About › Trail Data (OGL-Ontario, OGL-Canada). USGS and OpenStreetMap not approved yet. |
| Hiker Hub (Dec 20) | **Changed (Miguel):** the rail of four buttons on Home is now one hiker button that opens the **Hiker Hub**, a short sheet over the map with four cards: Trails & Parks, History, Stats and Settings. Each card says what's there now (downloaded trails, number of hikes, this week's distance, units and map style). Choosing one closes the hub and opens that screen as before. Recording stays one tap away on the Start button. |
| Hub navigation (Dec 20) | **Changed (Miguel):** every screen opened from the Hiker Hub (Trails & Parks, History, Stats, Settings) is pushed inside the hub, with the system back button ("‹ Hiker Hub") at the top left, following Apple's hierarchical navigation pattern; deeper screens (a trail's details, a session, Licence) have their own back buttons. The hub sheet grows to full height for a pushed screen and returns to its short height on the hub. A swipe down closes it (**changed, Miguel:** no Done button); showing a trail, a place or a downloaded trail on the map closes it too. **Changed (Miguel):** an Apple Maps trail or park picked in Trails & Parks opens its trail card on the same stack (back returns to the list), with **Show on Map** to close the hub and fly there; a trail tapped on the Home map still opens the card as its own sheet with Done, since there is nothing to go back to. |
| Trail search (Dec 20) | **New (Miguel):** Trails & Parks has the standard search field under its bar (always showing). It narrows the Apple Maps places, the open data trails (by name, association or manager) and Saved, with Apple's "No results" view when nothing matches. It searches what the list already has (within 20 km), so it adds no lookups; searching farther away would need a new network rule. |
| Precipitation map (Dec 20) | **New (Miguel):** an animated rain and snow forecast for the next 12 hours. WeatherKit has no radar or map images and no next-hour rain in Canada, so HikApp asks it for the hourly forecast at a 5 × 5 grid of points 7.5 km apart (30 km square around you) and draws its own map, blending between points (greens to red for rain, blues for snow), about a second per hour with a cross-fade, a pause at the end, then again; Reduce Motion shows the current hour. Miguel chose this over Environment Canada's radar (a new network source). It shows on the Home map, with a fourth reading in the weather widget (**changed, Miguel:** an animated rain cloud and the hour the animation is showing; a tap opens the full map), and as a **Precipitation** card in the Hiker Hub (beside Stats; Settings is the full-width card below, Miguel) (play, pause, a slider for any hour, legend). Settings › Precipitation Map › Show on Home Map (on by default; needs Weather on). The Apple Weather mark and legal link show with it. |
| Appearance (Dec 20) | **New (Miguel):** Settings starts with an Appearance choice: System, Light or Dark (segmented control; System is the default). It is set on the app's windows, so every screen, sheet and system control follows it. Overlays on satellite maps keep the dark palette in every theme, and the start screen stays dark, as before. |
| Weather widget always on (Dec 20) | **Changed (Miguel):** the weather widget always shows on Home, unless Weather is off in Settings. Until readings arrive it keeps its place with dashes (--°, -- km/h, --%) and says Finding you, Loading or Tap to retry; Home refreshes it every 15 minutes and retries a failed request after a minute. On the iPhone it was failing because WeatherKit was not switched on under App Services for the HikApp App ID. |
| Trail card (Dec 20) | **Changed (Miguel):** Apple's place card for an Apple Maps trail or park had no way to download a route (Apple Maps has no trail paths). It is replaced by HikApp's own card: name, kind and distance, **Routes you can download** (Ontario Trail Network and Parks Canada trails within 2 km of the place, names that match first, each opening its details and Download), and Directions / Open in Apple Maps. Miguel approved that opening the card looks up names and lengths around the place, like the Trails nearby list; a route still downloads only on Download. |
| Route preview (Dec 20) | **New (Miguel):** a trail's details open with a satellite preview of its path (simplified route fetched when the details open, kept in memory only; Download still fetches and keeps the full route). The path is coloured by effort when that is known: from the elevations along the route (each ~100 m at 1.25 m/s, by the same Effort rule as recorded walks), else from Parks Canada's summer difficulty (Easy, Moderate, Difficult = Hard) as one colour, else the neutral lime line; a legend under the preview says which. Downloaded trails on the Home map use the same colours. |
| Apple Watch (Phase 6) | Watch app target `HikAppWatch` (com.miguelserna.hikapp.watchkitapp), embedded in the iPhone app. Start on either device: starting on the iPhone opens HikApp on the Watch; starting on the Watch opens the recording screen on the iPhone. The Watch runs the workout session (heart rate, calories) and mirrors it to the iPhone, which records the GPS route and sends its distance back so both screens agree. Pause, resume and end work from either device. **The iPhone saves the workout** from its summary (Hike or Walk, Save or Discard) and the Watch discards its copy, so a workout is never saved twice and the Hike/Walk choice still sets the type (this replaces "only the primary device saves"). If the iPhone can't be reached when the Watch starts, the Watch records its own route and saves the workout to Health itself (it then is not in the iPhone's history). Watch screens: Start; metrics (time in lime, distance, heart rate, calories, Recording/Paused chip); controls page (round Pause/Resume and red End, as on the iPhone); a short finish screen. Always dark, Woodland Green palette. |
| Route by effort | The route is coloured by effort: lime (easy), yellow (moderate), amber (hard), red (max), with a crisp line and a soft glow like the field outline in Miguel's reference. Effort is rated per stretch of about 60 m from pace and slope: climbing counts as extra distance (Naismith: about 8 m of walking per metre up), steep descents a little; the result is an equivalent flat speed (easy under 1.35 m/s, moderate to 1.75, hard to 2.3, max above). Markers are pills like the reference's status badges (dark glass, a round badge in the effort colour, a stem and a dot on the route): Start with a flag, each km or mile with its number in the colour of that km's effort, Finish with the last km's effort. The current position is a navigation-style arrow (Miguel's Smart Navigation reference, in the app's colours): an arrowhead in the current effort colour with a porcelain edge and a glow, over a slowly pulsing halo, pointing the way you're moving (GPS course, or the direction of the last stretch) while the map turns heading-up, and the island's pace takes the same colour. The summary and history maps have an Effort legend. Routes saved without times or altitudes stay one colour. |
| App icon | Miguel's glass badge: the lime hiker on a dark glass disc with a frosted rim. iPhone: the badge centred on a dark green-black gradient (#1E2826 to #080F0E) with a soft shadow, so the rounded-square mask never shows white corners. Watch: the badge fills the circle. Single 1024 px images (`AppIcon` in `Assets.xcassets` and `WatchApp/WatchAssets.xcassets`). |
| TestFlight (Phase 7 start) | Miguel asked to upload to TestFlight after the device test. The iPhone app has a privacy manifest (`Sources/PrivacyInfo.xcprivacy`: no tracking, no data collected, UserDefaults read for the app's own settings, reason CA92.1) and `ITSAppUsesNonExemptEncryption = NO` (only the system HTTPS used by WeatherKit). App Store Connect app "HikApp" (ID 6849717310, SKU hikapp). Internal group **Me** (automatic distribution). **Changed (Miguel):** Miguel asked for a public link, so an external group **Public Testers** has an open public link (https://testflight.apple.com/join/JwEjnhCx); build 1.0 (1) was submitted for TestFlight beta review. Privacy policy: a public Google Doc. App Store screenshots: 8 iPhone (Apple style, dark palette) and 5 Watch screens on the 1.0 version page. App Store submission still waits for Miguel. |
| Crash-safe save (Phase 1) | The session in progress is saved to one file every 30 seconds and when the app leaves the screen. That file uses "protected until first unlock" instead of complete protection, because it must stay writable while the phone is locked in a pocket. It is deleted when the session is finished or discarded. The SwiftData history (Phase 2) keeps complete protection. |

## Current state (as of commit 5bee881)

About 1,600 lines of SwiftUI. Welcome → Home map → Active hike (route, time, distance, elevation, steps, heart rate, calories, weather) → Summary → "Delete & Finish" wipes everything.

Known problems:
1. Tracking stops when the screen locks (`allowsBackgroundLocationUpdates = false`, no background mode).
2. No history; every session is deleted.
3. The `.build/` folder (about 4,780 files) is committed even though `.gitignore` lists it.
4. The repo has both `Package.swift` and `HikApp.xcodeproj`. The Xcode project is the one to use.
5. Deployment target is iOS 16 and Swift 5.
6. Elevation uses GPS altitude only, which is noisy.
7. README describes the old "zero data at rest" model.

## Screens

1. **Home**: full-screen map (muted style), weather chip (glass, top left), "This week" glass card (distance, time, sessions), big Start button at the bottom, History and Settings buttons.
2. **Active session**: map follows the user with the route drawn in the accent colour. At the top, an **island pill** (see design notes): compact shows time and distance, tap to expand into a glass panel with pace, elevation gain, heart rate, steps and calories. Glass control bar at the bottom: Pause/Resume, and Finish (press and hold to avoid accidental stops).
3. **Summary**: route map, stat grid, Hike/Walk tag, **Save** (saves to history and Health) or **Discard** (with confirmation).
4. **History**: list grouped by month. Each row shows a small route thumbnail, date, tag, distance and time. Tap opens the detail screen (same layout as Summary). Swipe to delete.
5. **Stats**: Week / Month toggle; totals for distance, moving time, elevation gain and session count; bar chart (Swift Charts) for the period.
6. **Settings**: Units (Automatic / Metric / Imperial), Apple Health on/off, Weather on/off, Delete all data, a privacy statement in plain words, About and licences.
7. **Watch**: Start; during the session show time, distance and heart rate; Pause/Resume and End.

## Data model (SwiftData, on device only)

`Session`
- `id: UUID`, `startDate`, `endDate`, `kind` (hike/walk)
- `distance` (m), `duration` (s), `movingTime` (s)
- `elevationGain`, `elevationLoss`, `minAltitude`, `maxAltitude` (m)
- `averageSpeed`, `maxSpeed` (m/s), `steps`
- `averageHeartRate`, `maxHeartRate`, `activeCalories` (optional)
- `routeData: Data` (encoded array of lat, lon, altitude, timestamp; stored with `@Attribute(.externalStorage)`)
- `healthWorkoutID: UUID?` (set when saved to Health)

Rules: `ModelConfiguration(cloudKitDatabase: .none)`; store files use complete file protection. A session in progress is checkpointed to disk every 30 seconds, so a crash or kill does not lose the hike; on next launch the app offers to finish or discard it.

## Technical approach

- **Location**: `CLLocationUpdate.liveUpdates(.fitness)` plus `CLBackgroundActivitySession` while a session runs, so "When In Use" permission is enough (no "Always" prompt). Add `location` to `UIBackgroundModes`. Keep the accuracy filter (drop fixes worse than 50 m).
- **Elevation**: use `CMAltimeter` relative altitude for gain and loss when available; fall back to GPS altitude with smoothing.
- **Steps**: `CMPedometer` (already used).
- **Health**: `HKWorkoutSession` + `HKLiveWorkoutBuilder` (available on iPhone from iOS 26) with `HKWorkoutRouteBuilder` for the route. Request write for workouts and workout routes; read heart rate and active energy.
- **Watch**: when the Watch app starts or joins a session, the Watch runs the primary `HKWorkoutSession` (better heart rate) and mirrors it to the iPhone; the iPhone records the GPS route. Only the primary device saves the workout, so it is never saved twice. Without a Watch, the iPhone runs the session itself.
- **Weather**: WeatherKit, fetched at most every 15 minutes or 10 km (existing logic). Show the Apple Weather attribution and legal link (required by Apple).
- **Units**: `Measurement` + `MeasurementFormatter`; setting overrides the locale.
- **Architecture**: SwiftUI, Swift 6 language mode, `@Observable` models, one `SessionRecorder` that owns location, motion, altimeter and Health for an active session.
- **Privacy files**: `PrivacyInfo.xcprivacy` declaring no tracking and no collected data; usage strings in plain words.

## Phases

Each phase ends with: build passes, tests pass, app runs in the simulator, screenshots shown to Miguel, then commit and push to `v2`.

0. **Housekeeping**: remove `.build/` from git; make `HikApp.xcodeproj` the single source of truth (move tests into an Xcode test target, remove `Package.swift` and `.swiftpm/`); remove `.vscode/` and `.github/copilot-instructions.md`; iOS 26, Swift 6; check team `LTA88BWZS2` and bundle ID `com.miguelserna.hikapp`.
1. **Reliable tracking**: background location, altimeter, crash-safe checkpointing, Pause/Resume, hold-to-finish.
2. **History**: SwiftData model, Save/Discard on the summary, Hike/Walk tag, History list and detail, delete one and delete all.
3. **Apple Health**: workout session, save workout with route, heart rate and calories, Health toggle in Settings.
4. **Stats and units**: Stats screen with week/month totals and chart; units setting.
5. **Design pass**: apply the design notes below to every screen, in dark and light.
6. **Apple Watch app**: watchOS target, start/pause/end, mirroring to iPhone.
7. **App Store prep**: privacy policy page, privacy label, WeatherKit attribution check, app icon check, screenshots, new README, TestFlight build. Stop and ask Miguel before submitting for review.

## Design notes

Direction: dark-first, map-first, calm and data-clear, with Liquid Glass panels over the map. Also works in light mode.

- **Colour** (updated 19 Dec, from Miguel's palettes): dark mode uses **Woodland Green** (#0B1514 background, #1D3228, #385841, #699B7A, #A1AB74 accent); light mode uses **Sage Porcelain** (#EDEED7 background, #748E7C, #A3B7A7, #CEDBCB, #AB9C7A). `AccentColor` is #A1AB74 (dark) and #385841 (light). Red and amber only for meaning (finish, heart rate, paused). Faint topographic lines behind screens without a map.
- **Type**: SF Pro. Large numbers in a light weight with tabular digits; units small and muted; short labels in sentence case under the number (Tesar, the globe). Key/value lists put the label above the value. Mono uppercase only for map tags (START, FINISH, 1 KM).
- **Maps**: satellite 3D terrain by default in both modes, with a dark green wash (Tesar); Settings › Map offers the muted standard map. Route as a pale line with a soft glow; mono tags for start, finish and each km or mile; scale and start coordinates on the summary map.
- **Island pill** (from the Island Navigator reference): a black or glass capsule at the top of the active screen. Compact: time and distance. Tap: it springs open with a slight bounce into a wide rounded panel with the full stats, then folds back on tap or after a few seconds. A thin accent progress arc can run inside the pill (for example toward a distance goal, later). Respect Reduce Motion (no bounce, simple fade).
- **Cards** (from the Tesar reference): clear stat cards with one large number, a unit, and a short label. Group related stats; no dense tables.
- **Map**: muted map style, route as a glowing accent line, current position as a clear dot. Follow mode with a re-centre button.
- **Glass**: use the system Liquid Glass (`.glassEffect`, `GlassEffectContainer`) for floating controls and panels over the map. Do not stack glass on glass.
- **Motion**: spring animations, short and purposeful. Haptics on Start, Pause and Finish.
- **One hand**: primary controls in the bottom third; targets at least 44 pt.

References: see `docs/design/references.md`. Miguel may add more screenshots to `docs/design/` later; check that folder before each design phase.

## Open items

- The X posts and YouTube video in the reference list were read in Phase 5 (notes in `docs/design/references.md`).
- Where to host the privacy policy page (suggestion: GitHub Pages from this repo).
- Photos on the route: planned for a later version.
