# TaskFlow — Agent Entry Point

Load `ai/INDEX.md` before navigating, then open **one** doc from the router below. Never recursively scan the repo. `ai/manifest.json` is the machine-readable form of this file.

## Always binding

- **MVVM:** Views observe and delegate; ViewModels mutate. `@Observable` only (never `ObservableObject`/`@Published`); `@Query` in views; `modelContext` from view; `update()` after `modelContext.save()`. Details: `ai/ARCHITECTURE.md`.
- **Product invariants (do not deviate):**
  1. Exactly one domain: Work (`ReminderListGroup`, locked by `AreaReconciler`). No second domain; users cannot create/rename/delete domains.
  2. No root tab bar and no search bar/surface. Root shows the Work task list only. Never add project/list/group tabs or `Later`/`Tomorrow`/`Upcoming` surfaces.
  3. Lists are optional organization inside Work; list/domain schema stays compatible but the app exposes only Work. No new model fields for this distinction.
  4. The Work view shows Work tasks (overdue/due-today and future/undated as defined by the live view). There is no cross-domain or Home/Personal surface.
  5. One protected Inbox for Work, identified by domain + name `Inbox`; never add a persisted pointer.
  6. Extra/legacy groups fold into Work on launch, preserving lists and tasks.
  7. Stored domain remains `Work`. Do not reintroduce `Personal`/`Home` display aliases.
  8. No sidebar, tab bar, or `NavigationSplitView` root. Root navigation is the Work task list.
- Docs beat code when they disagree; fix the code, not the invariants.
- **CloudKit:** any new field, relationship, or rename on an existing `@Model` requires a strictly higher `CURRENT_PROJECT_VERSION`. Details: `ai/CONVENTIONS.md`.
- **Naming:** "Ahead" in customer-facing copy (App Store title: "Ahead: Work & Life Planner"); "TaskFlow" is internal only.
- Never commit `.derivedData/`, `DerivedData/`, `build/`, `.ralph/runs/`, or `.env`.
- **Git:** rebase onto latest `origin/main` before making changes; keep pushes fast-forward. Never force-push `main`.

## Context router

| Task | Read |
|---|---|
| Architecture, navigation, new feature | `ai/ARCHITECTURE.md` |
| Find a file, symbol, or live vs legacy code | `ai/REPO-MAP.md` |
| Edit Swift, dates, colors, schema, CloudKit | `ai/CONVENTIONS.md` |
| Build, test, CI, release, env vars, scripts | `ai/OPERATIONS.md` |
| Blog, Dev.to, marketing copy | `ai/CONTENT.md` |

## Stale content

`openspec/`, `content/`, `Docs/`, `CHANGELOG.md`, `.codex/`, `.amazonq/`, `.agents/tasks/archive/`, and `.ralph/` were removed as stale. Do not recreate them; `ai/` docs are the source of truth.

## Quick commands

```bash
xcodebuild -project TaskFlow.xcodeproj -scheme TaskFlow -destination 'generic/platform=iOS Simulator' build
```
