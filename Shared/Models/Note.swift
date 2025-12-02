import Foundation

/// Represents a note exported from Apple Notes
/// Mirrors the schema from packages/schema
struct Note: Identifiable, Codable, Sendable, Hashable {
    let id: String
    let title: String
    let preview: String
    let body: String
    let createdAt: String
    let updatedAt: String

    /// Extract URL-safe slug from note ID
    /// x-coredata://UUID/ICNote/p698 -> p698
    var slug: String {
        if let match = id.range(of: "/([^/]+)$", options: .regularExpression) {
            return String(id[match]).dropFirst().description
        }
        // Fallback: use base64 encoding
        return Data(id.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .prefix(12)
            .description
    }

    /// Parse the updatedAt string into a Date
    var updatedDate: Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: updatedAt)
    }

    /// Parse the createdAt string into a Date
    var createdDate: Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: createdAt)
    }
}

/// Folder information from Apple Notes
struct NoteFolder: Identifiable, Codable, Sendable, Hashable {
    let id: String
    let name: String
    let path: String
    let noteCount: Int

    init(id: String = UUID().uuidString, name: String, path: String, noteCount: Int = 0) {
        self.id = id
        self.name = name
        self.path = path
        self.noteCount = noteCount
    }
}
