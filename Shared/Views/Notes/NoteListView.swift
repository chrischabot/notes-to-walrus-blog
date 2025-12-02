import SwiftUI

/// Left pane showing notes list with search - styled like iCloud Notes
struct NoteListView: View {
    @Binding var notes: [Note]
    @Binding var selectedNote: Note?
    @Binding var searchText: String
    let isLoading: Bool

    var body: some View {
        VStack(spacing: 0) {
            // Search bar
            searchBar

            Divider()
                .foregroundStyle(Theme.Colors.separator)

            // Notes list
            if isLoading {
                Spacer()
                ProgressView()
                    .scaleEffect(0.8)
                Spacer()
            } else if filteredNotes.isEmpty {
                Spacer()
                Text(searchText.isEmpty ? "No notes in this folder" : "No matching notes")
                    .font(Theme.Typography.noteBody)
                    .foregroundStyle(Theme.Colors.textSecondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(filteredNotes) { note in
                            NoteListItemView(
                                note: note,
                                isSelected: selectedNote?.id == note.id
                            )
                            .onTapGesture {
                                withAnimation(Theme.Animation.selection) {
                                    selectedNote = note
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                }
            }
        }
        .background(Theme.Colors.listBackground)
    }

    private var filteredNotes: [Note] {
        if searchText.isEmpty {
            return notes
        }
        return notes.filter { note in
            note.title.localizedCaseInsensitiveContains(searchText) ||
            note.preview.localizedCaseInsensitiveContains(searchText)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14))
                .foregroundStyle(Theme.Colors.textTertiary)

            TextField("Search all notes", text: $searchText)
                .textFieldStyle(.plain)
                .font(Theme.Typography.searchPlaceholder)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Theme.Colors.fillTertiary)
        .cornerRadius(Theme.Layout.cornerRadiusSmall)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
}

#Preview {
    NoteListView(
        notes: .constant([
            Note(
                id: "1",
                title: "Must-Reads",
                preview: "Mochary Method: Director and C level management",
                body: "",
                createdAt: ISO8601DateFormatter().string(from: Date()),
                updatedAt: ISO8601DateFormatter().string(from: Date())
            ),
            Note(
                id: "2",
                title: "Interesting things",
                preview: "In-memory Sui Sandbox for testing smart contracts",
                body: "",
                createdAt: ISO8601DateFormatter().string(from: Date()),
                updatedAt: ISO8601DateFormatter().string(from: Date())
            )
        ]),
        selectedNote: .constant(nil),
        searchText: .constant(""),
        isLoading: false
    )
    .frame(width: 320, height: 400)
}
