# Architecture & Product Model

Load this for architectural, navigation, or new-feature decisions.

## MVVM rules (binding)

1. Views never contain business logic or data mutations. They observe ViewModel state and delegate actions.
2. All ViewModels are `@Observable` classes. Never `ObservableObject` / `@Published`.
3. Views own `@Query` for SwiftData fetching. ViewModels receive data via `update()` — no `@Query` in ViewModels.
4. ViewModels receive `modelContext` at init from the view's `@Environment(\.modelContext)`.
5. ViewModels are co-located with their View in the same feature folder.
6. UI-only state (`@FocusState`, sheet booleans via `@State`, `@Environment(\.dismiss)`) stays in the view.
7. Every mutation calls `update()` **after** `modelContext.save()`. `@Model` objects compare by `persistentModelID`, so `onChange(of:)` cannot see property-only changes. For inserts/deletes, add/remove from `allTasks` before `update()`.

Co-location: `Features/` holds screens (View + ViewModel); `Views/Components/` holds shared UI; `DesignSystem/` holds tokens; `Utilities/` holds stateless helpers; `Models/` holds SwiftData types and reconciliation.

## Product invariants (binding)

If code disagrees with these, the docs are the target — fix the code.

1. Exactly one domain: Work, represented by `ReminderListGroup` (legacy type name), seeded and locked by `AreaReconciler`. No second domain; users cannot create/rename/delete domains.
2. No root tab bar and no search bar/surface. Root shows the Work task list only. No tabs for projects, lists, user groups, Home/Personal, or legacy `Later`/`Tomorrow`/`Upcoming`.
3. Projects/lists are optional organization inside Work. The model stays domain-compatible, but the app exposes only Work. Projects never become tabs.
4. The Work view shows Work tasks (overdue/due-today and future/undated as defined by the live view). There is no cross-domain or Home/Personal surface.
5. Work owns one protected Inbox bucket. New tasks without a project land there. Identity is domain membership + canonical name `Inbox`; never add a persisted pointer (CloudKit schema is sealed).
6. No new model fields for the domain/project distinction. Extra/legacy groups fold into Work on launch, preserving lists and tasks.
7. Stored domain remains `Work`. Do not reintroduce `Personal`/`Home` display aliases.
8. No sidebar, tab bar, or `NavigationSplitView` root. Root navigation is the Work task list.

Source of truth: `Features/MainTabView.swift`, `Features/Search/SearchViewModel.swift`, `Models/AreaReconciler.swift`, `Features/Areas/AreaTasksViewModel.swift`.

## Stale patterns to reject

- Sidebar navigation, `NavigationSplitView`, project tabs, user-created groups.
- Home/Personal surfaces, per-area time views, cross-domain Today sections.
- Extending `Features/Home/`, `Features/Tasks/Timeline/`, or the `Today`/`Tomorrow`/`Upcoming` stub views.

`openspec/` was deleted in `0c991b4`; its old change proposals are not authoritative. Do not resurrect them.
