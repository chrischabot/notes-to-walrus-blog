import SwiftUI

/// Card for selecting the Notes folder
struct FolderPickerView: View {
    let selectedFolder: String
    let noteCount: Int
    var isLoading: Bool = false
    let onSelect: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack {
                Image(systemName: "folder")
                    .foregroundStyle(Theme.Colors.textSecondary)

                Text("Notes Folder")
                    .font(Theme.Typography.listTitle)
                    .foregroundStyle(Theme.Colors.textPrimary)

                Spacer()

                Button("Change Folder") {
                    onSelect()
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.Colors.link)
            }

            HStack {
                if isLoading {
                    ProgressView()
                        .scaleEffect(0.7)
                } else {
                    Text(selectedFolder)
                        .font(Theme.Typography.noteBody)
                        .foregroundStyle(Theme.Colors.textPrimary)

                    Text("(\(noteCount) notes)")
                        .font(Theme.Typography.listPreview)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
        }
        .padding(Theme.Spacing.lg)
        .cardStyle()
    }
}

/// Sheet for selecting a folder from available folders
struct FolderSelectionSheet: View {
    let folders: [NoteFolder]
    @Binding var selectedFolder: String
    @Environment(\.dismiss) private var dismiss
    @State private var customFolderPath: String = ""
    @State private var showCustomInput = false

    var body: some View {
        NavigationStack {
            List {
                // Custom folder input section
                Section {
                    if showCustomInput {
                        HStack {
                            TextField("Folder path (e.g., Blog or Notes/Blog)", text: $customFolderPath)
                                .textFieldStyle(.roundedBorder)

                            Button("Use") {
                                if !customFolderPath.isEmpty {
                                    selectedFolder = customFolderPath
                                    dismiss()
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(customFolderPath.isEmpty)
                        }
                    } else {
                        Button {
                            customFolderPath = selectedFolder
                            showCustomInput = true
                        } label: {
                            HStack {
                                Image(systemName: "pencil")
                                Text("Enter folder path manually")
                            }
                        }
                    }
                } header: {
                    Text("Custom")
                }

                // Folders from Apple Notes
                if !folders.isEmpty {
                    Section {
                        ForEach(folders) { folder in
                            Button {
                                selectedFolder = folder.path
                                dismiss()
                            } label: {
                                HStack {
                                    Image(systemName: folder.path == selectedFolder ? "folder.fill" : "folder")
                                        .foregroundStyle(folder.path == selectedFolder ? Color.accentColor : .secondary)

                                    VStack(alignment: .leading) {
                                        Text(folder.name)
                                            .foregroundStyle(.primary)
                                        Text("\(folder.noteCount) notes")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    if folder.path == selectedFolder {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text("Folders from Notes")
                    }
                }
            }
            .navigationTitle("Select Folder")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 400)
        #endif
    }
}

#Preview {
    VStack {
        FolderPickerView(
            selectedFolder: "Blog/Published",
            noteCount: 24,
            onSelect: {}
        )

        FolderPickerView(
            selectedFolder: "Blog",
            noteCount: 0,
            isLoading: true,
            onSelect: {}
        )
    }
    .padding()
}
