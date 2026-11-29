# Vela — Agent Entry Point

`AGENTS.md` is the only agent guidance doc. `ai/manifest.json` indexes the live source areas, key files, and commands. Read only the files you need; do not recursively scan the repo.

## Always binding

- **MVVM:** Views observe and delegate; ViewModels mutate. `@Observable` only (never `ObservableObject`/`@Published`); `@Query` in views; `modelContext` from view; `update()` after `modelContext.save()`.
- **Product invariants (do not deviate):**
  1. Exactly one domain, Work (`ReminderListGroup`, enforced in `DomainTasksView.ensureWorkDomain()`). No Personal/Home domain, no third domain, no user-created/renamed/deleted domains.
  2. The app is single-page: `ContentView` hosts `DomainTasksView` directly. No `TabView`, no separate Search screen, no sidebar, and no `NavigationSplitView` root.
  3. Search is inline via `.searchable` on the Work page; it filters Work tasks by title and notes. Never reintroduce a search tab.
  4. Lists are optional organization inside Work; a list's domain is fixed to Work. No new model fields for this distinction.
  5. Overdue and due-today tasks appear in Work; future/undated tasks stay in Work.
  6. One protected Inbox in Work, identified by name `Inbox`; never add a persisted pointer.
  7. On launch, all non-Work groups (including legacy Personal) fold into Work, preserving lists and tasks; duplicate `Inbox` lists merge into the Work Inbox and are deleted.
- Keep docs and code in sync; fix drift instead of preserving stale documentation. Product invariants are binding.
- **CloudKit:** any new field, relationship, or rename on an existing `@Model` requires a strictly higher `CURRENT_PROJECT_VERSION`. Current schema: `VelaSchemaV10` in `Vela/Models/TaskItem.swift`.
- **Naming:** "Vela" is the product and internal name. Keep bundle ID `com.samson.wednesday` and CloudKit container `iCloud.com.samson.wednesday` for continuity.
- Never commit `build/`, `DerivedData/`, `.derivedData/`, `.ralph/`, `.email-agent/`, or `.env`.
- **Git:** rebase onto latest `origin/main` before making changes; keep pushes fast-forward. Never force-push `main`.

## Current layout

`ai/manifest.json` is the source of truth for live paths. Files and folders not listed there are not part of the current app.

## Quick commands

```bash
xcodebuild -project Vela.xcodeproj -scheme Vela -destination 'generic/platform=iOS Simulator' build
```
