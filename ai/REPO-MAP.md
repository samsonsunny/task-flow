# Repository Map

55 Swift files / ~8.7k lines. Line counts are approximate and change over time; use them to decide whether to open a file or grep within it.

## Root

| Path | Role |
|---|---|
| `AGENTS.md` | Tier-0 agent entry point; binding invariants |
| `ai/` | This navigation system |
| `README.md` | Product overview, release/versioning process |
| `TaskFlow.xcodeproj/` | Xcode project; `PBXFileSystemSynchronizedRootGroup` auto-discovers sources |
| `TaskFlow/` | All app source |
| `scripts/publish-devto.mjs` | Forem API publisher (230 lines) |
| `scripts/email_agent.py` | Microsoft Graph read + SMTP send daemon with Outlook OAuth2; runs approved email requests via `opencode run` directly in the clean `main` checkout and pushes to origin |
| `scripts/email-agent` | Wrapper that creates `.email-agent/venv`, installs `msal`, and launches the daemon |
| `scripts/requirements-email-agent.txt` | Python dependency for the email daemon |
| `scripts/com.taskflow.email-agent.plist` | launchd agent for 60-second polling |
| `.opencode/agents/email-dev.md` | Restricted opencode agent used by the email daemon |
| `ci_scripts/` | Xcode Cloud version/tag script + release notes |
| `.github/workflows/devto-publish.yml` | PR → Dev.to draft; merge → live publish |
| `articles/` | Published article sources and Dev.to distribution log |
| `package.json` | Dev dependencies only (`app-store-scraper`, `playwright`); no scripts |

Never load: `.derivedData/`, `DerivedData/`, `build/`, `.env`, `.email-agent/`, `.DS_Store`. Xcode user-data and Ralph state were removed; do not re-add them.

## Source tree

### Live surfaces

| Directory | Files / lines | Entry point |
|---|---|---|
| `App/` | 3 / ~200 | `TaskFlowApp.swift`, `ContentView.swift`, `AppState.swift` |
| `Features/` root | 1 / 59 | `MainTabView.swift` — root wrapper for Work view (no tab bar/search) |
| `Features/Areas/` | 2 / 449 | `AreaTasksView.swift`, `AreaTasksViewModel.swift` — Work screen |
| `Features/Editor/` | 5 / 1,040 | `EditorView.swift`, `EditorViewModel.swift`, `Draft.swift` |
| `Views/Components/` | 3 / ~530 | `TaskRowView.swift`, `UndoToast.swift`, `SelectionCircle.swift` |
| `Models/` | 4 / 1,631 | `TaskItem.swift`, `AreaReconciler.swift` |
| `DesignSystem/` | 4 / 179 | `Colors.swift`, `Typography.swift`, `Theme.swift`, `Radius.swift` |
| `Utilities/` | 6 / ~360 | `NotificationService.swift`, `SortOrderMidpoint.swift`, etc. |
| `Previews/` | 1 / 304 | `TaskPreviewData.swift` |

### Live helpers in a legacy-named folder

`Features/Tasks/Timeline/` keeps three files with no surviving UI. Do not delete them: active code depends on their date/ordering helpers. Do not add new screens here.

| Directory | Files / lines | Note |
|---|---|---|
| `Features/Tasks/Timeline/` | 3 / 1,157 | `ReminderSegment`, `ReminderSegmentLogic`, `TaskUIModel`, `ReminderSegmentViewModel` helpers |

Deleted as dead code: `Features/Home/`, `Features/Today/`, `Features/Search/`, `Features/Settings/`, `TimelineView.swift`, and the `Today`/`Tomorrow`/`Upcoming` stub views.

## File-level index

### App + Models + Previews

| File | Lines | Declares / role |
|---|---:|---|
| `App/TaskFlowApp.swift` | 124 | `TaskFlowApp` — container, schema, CloudKit config |
| `App/ContentView.swift` | 48 | `ContentView` — root host |
| `App/AppState.swift` | 98 | `AppState` — app-level state |
| `Models/TaskItem.swift` | 1,180 | `TaskItem`, `ReminderList`, `ReminderTag`, schema versions V1–V3 |
| `Models/AreaReconciler.swift` | 337 | `AreaNames`, `LockedAreaState` — seeds/locks Work and folds legacy groups |
| `Models/SortOrderBackfill.swift` | 80 | Sort order migration helper |
| `Models/ListSection.swift` | 35 | `ListSection` |
| `Previews/TaskPreviewData.swift` | 304 | `TaskPreviewData` — preview container/seeds |

### Features/Areas and Editor

| File | Lines | Declares / role |
|---|---:|---|
| `Areas/AreaTasksView.swift` | 250 | `AreaTasksView` |
| `Areas/AreaTasksViewModel.swift` | 199 | `AreaTasksViewModel` |
| `Editor/EditorView.swift` | 406 | `ReminderEditorView`, `SubtaskScheduleConfig` |
| `Editor/EditorViewModel.swift` | 252 | `ReminderEditorViewModel` |
| `Editor/Draft.swift` | 192 | `ReminderDraft`, `ReminderDraftMapper` |
| `Editor/DatePickerSheet.swift` | 135 | `TaskScheduleDatePickerSheet` |
| `Editor/DatePickerViewModel.swift` | 55 | `TaskScheduleDatePickerViewModel`, `ExpandedPicker` |

### Shared UI + utilities

| File | Lines | Declares / role |
|---|---:|---|
| `Views/Components/TaskRowView.swift` | 457 | `TaskRowView`, `DueDateAction` |
| `Views/Components/UndoToast.swift` | 59 | `UndoToast` |
| `Views/Components/SelectionCircle.swift` | 26 | `SelectionCircle` |
| `Utilities/NotificationService.swift` | 153 | `NotificationService`, `DailyReminderKeys` |
| `Utilities/SortOrderMidpoint.swift` | 96 | Ordering math |
| `Utilities/TaskTreeFlattener.swift` | 71 | `TaskTreeFlattener`, `FlatTaskNode` |
| `Utilities/BadgeService.swift` | 19 | `BadgeService` |
| `Utilities/Haptics.swift` | 16 | `Haptics` |
| `Utilities/CompletionUndo.swift` | 9 | `CompletionUndo` |
| `DesignSystem/Colors.swift` | 58 | `AppColors` — semantic tokens |
| `DesignSystem/Typography.swift` | 65 | `AppFont` |
| `DesignSystem/Theme.swift` | 42 | `AppTheme`, `AppAppearance` |
| `DesignSystem/Radius.swift` | 14 | `AppRadius` |

### Shared helpers under `Features/Tasks/Timeline/`

| File | Lines | Declares / role |
|---|---:|---|
| `Tasks/Timeline/TimelineViewModel.swift` | 601 | `ReminderSegmentViewModel` — `nextSaturday`/`nextMonday` used by `EditorViewModel`, `DetailViewModel`, `TaskRowView` |
| `Tasks/Timeline/TimeSegments.swift` | 308 | `ReminderSegment`, `ReminderSegmentLogic` — `badgeCount` used by `BadgeService` |
| `Tasks/Timeline/TimelineSections.swift` | 248 | `TaskUIModel`, `UpcomingGroup`, `DatedSection` |
