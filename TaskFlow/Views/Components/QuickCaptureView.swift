import SwiftUI

enum QuickCaptureDestination: CaseIterable, Identifiable {
    case today
    case tomorrow
    case thought

    var id: String {
        switch self {
        case .today: return "today"
        case .tomorrow: return "tomorrow"
        case .thought: return "thought"
        }
    }
}

/// A single-place composer for capturing a task and choosing when it belongs.
struct QuickCaptureView: View {
    @Binding var title: String
    let domainLabel: String
    let tomorrowCount: Int
    let onCreate: (String, QuickCaptureDestination) -> Void

    @FocusState private var isFieldFocused: Bool
    @State private var destination: QuickCaptureDestination = .today

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canCreate: Bool {
        !trimmedTitle.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            composer
            destinationPicker
            footer
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(uiColor: .systemBackground))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color(uiColor: .separator).opacity(0.35), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.05), radius: 12, y: 4)
    }

    private var header: some View {
        HStack(spacing: 8) {
            EditorialStyle.eyebrow("Quick capture")
            Spacer(minLength: 0)
            Text(domainLabel)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(Color.accentColor.opacity(0.10))
                )
        }
    }

    private var composer: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "square.and.pencil")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .padding(.top, 3)

            TextField("What needs to get done?", text: $title, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.body.weight(.medium))
                .lineLimit(1...3)
                .focused($isFieldFocused)
                .onSubmit { commit() }

            if canCreate {
                Button {
                    title = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear capture")
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isFieldFocused ? Color.accentColor : Color.clear, lineWidth: 1.5)
        }
    }

    private var destinationPicker: some View {
        HStack(spacing: 8) {
            ForEach(QuickCaptureDestination.allCases) { option in
                destinationButton(for: option)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Text(
                tomorrowCount == 0
                    ? "Tomorrow is wide open"
                    : "\(tomorrowCount) planned for tomorrow"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)

            Spacer(minLength: 0)

            Button {
                commit()
            } label: {
                Label("Add to \(domainLabel)", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .disabled(!canCreate)
        }
    }

    private func destinationButton(for option: QuickCaptureDestination) -> some View {
        let selected = destination == option

        return Button {
            destination = option
            isFieldFocused = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: option.systemImage)
                Text(option.label)
                if option == .tomorrow && tomorrowCount > 0 {
                    Text("\(tomorrowCount)")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule()
                                .fill(selected ? Color.white.opacity(0.22) : Color.accentColor.opacity(0.14))
                        )
                }
            }
            .font(.caption.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Color.accentColor : Color(uiColor: .secondarySystemGroupedBackground))
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.accessibilityLabel)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func commit() {
        guard canCreate else { return }
        onCreate(trimmedTitle, destination)
        destination = .today
        isFieldFocused = false
    }
}

private extension QuickCaptureDestination {
    var label: String {
        switch self {
        case .today: return "Today"
        case .tomorrow: return "Tomorrow"
        case .thought: return "No date"
        }
    }

    var systemImage: String {
        switch self {
        case .today: return "sun.max.fill"
        case .tomorrow: return "sunrise.fill"
        case .thought: return "note.text"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .today: return "Add task for today"
        case .tomorrow: return "Add task for tomorrow"
        case .thought: return "Save thought without a date"
        }
    }
}
