import Foundation

/// Protocol for platform-specific Notes access
protocol NotesServiceProtocol: Sendable {
    /// Fetch available folders from Apple Notes
    func fetchFolders() async throws -> [NoteFolder]

    /// Read all notes from a specific folder path
    func readNotes(from folderPath: String) async throws -> [Note]

    /// Get the number of notes in a folder
    func noteCount(in folderPath: String) async throws -> Int

    /// Get the last modification date of any note in the folder
    func lastModificationDate(in folderPath: String) async throws -> Date?
}

/// Shared note folder information
struct NoteFolderInfo: Sendable {
    let path: String
    let noteCount: Int
    let lastModified: Date?

    var isEmpty: Bool {
        noteCount == 0
    }
}
