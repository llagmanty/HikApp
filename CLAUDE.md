# HikApp: instructions for Claude

You are building HikApp v2 for Miguel Serna: a private hike and walk tracker for iPhone and Apple Watch.

## Read first

1. `docs/PLAN.md`: decisions, screens, data model, technical approach and phases. It is the source of truth.
2. `docs/design/references.md` and any screenshots in `docs/design/`.

## Where things are

- GitHub: `llagmanty/HikApp`. Work on the `v2` branch. Merge into `main` only when Miguel says so.
- On Miguel's Mac the projects live on the SCW drive under `/Volumes/SCW/Claude/Projects`. Use the existing HikApp folder there if it exists (pull and check out `v2`); otherwise clone it there.
- Open `HikApp.xcodeproj`. Apple team `LTA88BWZS2`, bundle ID `com.miguelserna.hikapp`.

## Hard rules

- No login, accounts, analytics, crash reporters, ads or third-party SDKs. No Swift packages unless Miguel approves.
- No iCloud or CloudKit. Data stays on the device.
- Network calls go only to Apple (WeatherKit, and Apple Maps' nearby search and place cards for trails and parks) and to two open government trail services, Ontario's Land Information Ontario (Ontario Trail Network) and Parks Canada's trails layer: a list of nearby trails when the Trails nearby list or a trail's card opens, a trail's route, simplified and kept in memory only, when the user opens that trail's details (for the path preview), and its full route to keep only when the user taps Download (all approved by Miguel, Dec 20 2026; the trail card lookup and the preview approved the same evening). Nothing about the user is sent. Trail data is never bundled or downloaded ahead of time.
- Health access only with permission; read heart rate and active calories, save workouts with routes.
- Never weaken these rules to make something easier. If a feature seems to need it, stop and ask.

## How to work

- Go phase by phase, in the order in `docs/PLAN.md`. Do not start the next phase until Miguel has seen the current one.
- After each change: build, run the tests, run in the simulator, take screenshots in dark and light mode, and show them to Miguel.
- Miguel gives short directives ("remove X", "make it calmer"). Apply them, rebuild and show screenshots again. Keep changes consistent across all screens.
- Follow Apple's Human Interface Guidelines and the design notes in the plan. Explain HIG reasoning briefly when it drives a choice.
- Commit at the end of each phase with a clear message, then push to `v2`.
- Ask before anything that reaches other people or cannot be undone: App Store submission, TestFlight external groups, deleting branches, force-pushing.
- Update `docs/PLAN.md` when a decision changes, and note it in the Decisions table.
