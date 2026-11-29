import SwiftUI
import SwiftData

struct ContentView: View {
    var body: some View {
        DomainTasksView()
    }
}

struct NewTaskSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ReminderList.sortOrder, order: .forward) private var lists: [ReminderList]

    @State private var title = ""
    @State private var hasDueDate = false
    @State private var dueDate = Date()
    @State private var selectedListID: PersistentIdentifier?
    @State private var actions = TaskActionsViewModel()

    private var workLists: [ReminderList] {
        lists.filter { $0.group?.name == "Work" }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Task") {
                    TextField("Title", text: $title)
                }

                Section("Due Date") {
                    Toggle("Set due date", isOn: $hasDueDate)
                    if hasDueDate {
                        DatePicker("Date", selection: $dueDate, displayedComponents: [.date, .hourAndMinute])
                    }
                }

                Section("List") {
                    Picker("List", selection: $selectedListID) {
                        Text("None").tag(Optional<PersistentIdentifier>.none)
                        ForEach(workLists) { list in
                            Text(list.name).tag(Optional(list.persistentModelID))
                        }
                    }
                }
            }
            .onAppear {
                if selectedListID == nil {
                    selectedListID = (workLists.first { $0.name == "Inbox" } ?? workLists.first)?.persistentModelID
                }
            }
            .navigationTitle("New Task")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { addTask() }
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func addTask() {
        let list = workLists.first { $0.persistentModelID == selectedListID }
        actions.createTask(
            title: title,
            dueDate: hasDueDate ? dueDate : nil,
            hasTime: hasDueDate,
            list: list,
            in: modelContext
        )
        dismiss()
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [TaskItem.self, ReminderList.self, ReminderListGroup.self, ReminderTag.self])
}
