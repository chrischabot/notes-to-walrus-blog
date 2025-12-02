import SwiftUI

/// Individual note row styled exactly like iCloud Notes
struct NoteListItemView: View {
    let note: Note
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Title row
            Text(note.title)
                .font(Theme.Typography.listTitle)
                .foregroundStyle(isSelected ? Theme.Colors.selectedRowText : Theme.Colors.textPrimary)
                .lineLimit(1)

            // Date and preview row
            HStack(spacing: 0) {
                Text(formattedDate)
                    .font(Theme.Typography.listDate)
                    .foregroundStyle(isSelected ? Theme.Colors.selectedRowText.opacity(0.9) : Theme.Colors.textSecondary)

                Text("  ")

                Text(note.preview)
                    .font(Theme.Typography.listPreview)
                    .foregroundStyle(isSelected ? Theme.Colors.selectedRowText.opacity(0.8) : Theme.Colors.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, Theme.Spacing.listItemPaddingVertical)
        .padding(.horizontal, Theme.Spacing.listItemPaddingHorizontal)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isSelected ? Theme.Colors.selectedRow : Color.clear)
        .cornerRadius(Theme.Layout.cornerRadiusSmall)
        .contentShape(Rectangle())
    }

    private var formattedDate: String {
        guard let date = note.updatedDate else { return "" }

        let calendar = Calendar.current
        let formatter = DateFormatter()

        if calendar.isDateInToday(date) {
            formatter.dateFormat = "h:mm a"
        } else if calendar.isDateInYesterday(date) {
            return "Yesterday"
        } else if calendar.isDate(date, equalTo: Date(), toGranularity: .weekOfYear) {
            formatter.dateFormat = "EEEE"
        } else {
            formatter.dateFormat = "M/d/yy"
        }

        return formatter.string(from: date)
    }
}

#Preview {
    VStack(spacing: 0) {
        NoteListItemView(
            note: Note(
                id: "1",
                title: "Must-Reads",
                preview: "Mochary Method: Director and C level management",
                body: "",
                createdAt: ISO8601DateFormatter().string(from: Date()),
                updatedAt: ISO8601DateFormatter().string(from: Date())
            ),
            isSelected: true
        )

        NoteListItemView(
            note: Note(
                id: "2",
                title: "Interesting things",
                preview: "In-memory Sui Sandbox for testing smart contracts",
                body: "",
                createdAt: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-86400)),
                updatedAt: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-86400))
            ),
            isSelected: false
        )

        NoteListItemView(
            note: Note(
                id: "3",
                title: "About Me",
                preview: "Chris Chabot is the Head of Developer Relations at Mysten Labs",
                body: "",
                createdAt: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-172800)),
                updatedAt: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-172800))
            ),
            isSelected: false
        )
    }
    .background(Theme.Colors.listBackground)
    .frame(width: 320)
}
