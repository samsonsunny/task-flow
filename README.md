# Vela


Vela is a SwiftUI work task manager for iOS focused on three goals: capture work tasks or thoughts quickly, finish what is due today, and plan tomorrow. Data is stored with SwiftData and synced through a private CloudKit database.

## Product Overview

Vela keeps capture effortless: add a work task for today, tomorrow, or save an undated thought to the Work Inbox. The single Work page surfaces overdue and due-today tasks first, then shows tomorrow and later days with no tab bar. Search lives inline on that same page. The UI emphasizes clarity and low friction.

## Key Features

- Single-page app: one Work screen, no tab bar and no separate Search screen
- Exactly one permanent domain: Work
- Projects/lists as optional organization inside Work
- Work task surface with title-only needs-attention, upcoming, list, and completed sections
- Quick capture on Work saves to the Work Inbox: due today, tomorrow, or as an undated thought (Return adds for today)
- Needs-attention and coming-up sections show what to finish today and what is planned for tomorrow
- One Work Inbox bucket for tasks created without a project
- Legacy Personal groups fold into Work on launch; duplicate Inboxes merge into the Work Inbox
- Inline search on the Work page filters tasks by title and notes
- Full task capture sheet with title, due date, and list selection
- Local storage via SwiftData with iCloud sync

## Platforms

- iOS

## Data & Sync

Vela uses SwiftData with a private CloudKit database for sync across devices signed in to the same Apple ID. The versioned schema is `VelaSchemaV10` in `Vela/Models/TaskItem.swift`. Removing the Personal domain is a data migration only: no schema version bump is required.

## Project Structure

- `Vela/App`: App entry point and root views
- `Vela/Features`: Feature folders (View + ViewModel co-located)
- `Vela/Models`: SwiftData schema, models, and derived helpers
- `Vela/Views/Components`: Shared UI components
- `Vela/DesignSystem`: Shared editorial styling
- `Vela/Assets.xcassets`: Color sets and app symbols

## AI Agent Navigation

`AGENTS.md` is the agent entry point. `ai/manifest.json` is the machine-readable index of live source areas, key files, and commands.

## Color System

Color sets live in `Vela/Assets.xcassets` (for example `primaryAction`, `appBackground`, `surface`, `textPrimary`, `border`). Views use SwiftUI semantic colors and `Color.accentColor`; shared editorial styling lives in `Vela/DesignSystem/EditorialStyle.swift`.

## Getting Started

1. Open `Vela.xcodeproj` in Xcode.
2. Select an iOS target.
3. Build and run, or use `xcodebuild -project Vela.xcodeproj -scheme Vela -destination 'generic/platform=iOS Simulator' build`.

Build, test, release, and publishing commands are listed in `ai/manifest.json`.


## Branching Strategy

Trunk-based development with a single permanent branch:

- **`main`** — only branch. All development lands here directly.
- **Tags** (`v26.11.21`) mark released versions and are applied manually. Force pushes and deletions are blocked on `main`.

## Versioning

The version is whatever is committed in `MARKETING_VERSION` inside `Vela.xcodeproj/project.pbxproj`.

- Email-agent commits set `MARKETING_VERSION` to today's `YY.M.DD` before committing
- Manual daily commits should do the same
- CI never edits, commits, tags, or pushes a version change
- Daily builds reuse the committed version

## Xcode Cloud Workflows

| Workflow | Trigger | What it does |
|---|---|---|
| **CI** | Schedule — Tuesday 19:00 | Builds, distributes, and submits the committed version to App Store review; no tag or push |

The `CI` workflow is matched by name in the submission hook; its schedule is configured in App Store Connect, not in this repository.

## App Store submission

`ci_scripts/ci_post_xcodebuild.sh` submits the archive after a successful `CI` build. It reads the version and build number from the archive, then calls `ci_scripts/appstore_submit.py`, which uses the App Store Connect API to attach the uploaded build and submit the version for review. An existing review submission is left untouched.

One-time setup in App Store Connect:

1. Set the `CI` workflow's archive deployment preparation to `TestFlight and App Store` and its post-action distribution destination to `App Store Connect`.
2. Create a team API key with App Manager role; note the key ID, issuer ID, and downloaded `.p8`.
3. Add secret environment variables to that workflow: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_API_KEY_BASE64` (single-line base64 of the `.p8`).

The API key can submit to the store; keep it out of the repository and rotate it if exposed.

## Release Scripts (`ci_scripts`)

`ci_post_clone.sh` is intentionally a no-op. Version and tag changes are manual, so builds never mutate `main` behind your local checkout.

## Notes

This README is generated from the current codebase; if behavior changes, update the feature list to keep it accurate.
