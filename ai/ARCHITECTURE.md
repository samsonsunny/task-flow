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

1. Exactly two domains: Work and Personal, represented by `ReminderListGroup` (legacy type name), seeded and locked by `AreaReconciler`. No third domain; users cannot create/rename/delete domains.
2. Root tabs are fixed: Work, Home, Search. No tabs for projects, lists, user groups, or legacy `Later`/`Tomorrow`/`Upcoming`. Same tabs on every device/size class. Settings live behind the Search tab's gear; there is no More root tab.
3. Projects/lists are optional organization inside a domain. Every `ReminderList` belongs to exactly one domain; its domain is fixed at creation. Projects never become tabs.
4. Each domain tab shows its own Today section (overdue + due-today) for that domain. Future/undated tasks stay in their domain. There is no cross-domain Today tab.
5. Each domain owns one protected Inbox bucket. New tasks without a project land there. Identity is domain membership + canonical name `Inbox`; never add a persisted pointer (CloudKit schema is sealed).
6. No new model fields for the domain/project distinction. Extra groups fold into Work on launch, preserving lists and tasks.
7. Stored domains remain `Work`/`Personal`. Customer-facing copy renders the second domain as "Home" through `areaDisplayName`; no other display aliases.
8. No sidebar or `NavigationSplitView` root. Root navigation is the three-tab `TabView` (Work, Home, Search).

Source of truth: `Features/MainTabView.swift`, `Features/Search/SearchViewModel.swift`, `Models/AreaReconciler.swift`, `Features/Areas/AreaTasksViewModel.swift`.

## Stale patterns to reject

- Sidebar navigation, `NavigationSplitView`, project tabs, user-created groups.
- Per-area time views (Work's "Tomorrow", etc.).
- Extending `Features/Home/`, `Features/Tasks/Timeline/`, or the `Today`/`Tomorrow`/`Upcoming` stub views.

`openspec/` was deleted in `0c991b4`; its old change proposals are not authoritative. Do not resurrect them.
