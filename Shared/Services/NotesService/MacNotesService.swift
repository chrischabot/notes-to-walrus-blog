import Foundation

#if os(macOS)
/// macOS implementation of NotesService using AppleScript
actor MacNotesService: NotesServiceProtocol {

    // MARK: - NotesServiceProtocol

    func fetchFolders() async throws -> [NoteFolder] {
        let script = """
        tell application "Notes"
            set output to ""
            set allFolders to folders of default account
            repeat with aFolder in allFolders
                set folderName to name of aFolder
                set folderNoteCount to count of notes of aFolder
                set output to output & folderName & "\\t" & folderNoteCount & "<<<FOLDER>>>"
            end repeat
            return output
        end tell
        """

        let output = try await executeAppleScript(script)
        return parseFolders(from: output)
    }

    func readNotes(from folderPath: String) async throws -> [Note] {
        let script = buildReadNotesScript(for: folderPath)
        let output = try await executeAppleScript(script)
        return try parseNotes(from: output)
    }

    func noteCount(in folderPath: String) async throws -> Int {
        let folderRef = buildFolderReference(for: folderPath)
        let script = """
        tell application "Notes"
            return count of notes of \(folderRef)
        end tell
        """

        let output = try await executeAppleScript(script)
        return Int(output.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    }

    func lastModificationDate(in folderPath: String) async throws -> Date? {
        let folderRef = buildFolderReference(for: folderPath)
        let script = """
        tell application "Notes"
            set noteList to notes of \(folderRef)
            if (count of noteList) = 0 then
                return ""
            end if
            set latestDate to modification date of item 1 of noteList
            repeat with aNote in noteList
                set noteDate to modification date of aNote
                if noteDate > latestDate then
                    set latestDate to noteDate
                end if
            end repeat
            return latestDate as string
        end tell
        """

        let output = try await executeAppleScript(script)
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        return parseAppleScriptDate(trimmed)
    }

    // MARK: - AppleScript Execution

    private func executeAppleScript(_ script: String) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", script]

            let outputPipe = Pipe()
            let errorPipe = Pipe()
            process.standardOutput = outputPipe
            process.standardError = errorPipe

            do {
                try process.run()
            } catch {
                continuation.resume(throwing: NotesServiceError.scriptExecutionFailed(error.localizedDescription))
                return
            }

            process.waitUntilExit()

            if process.terminationStatus != 0 {
                let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
                let errorMessage = String(data: errorData, encoding: .utf8) ?? "Unknown error"
                continuation.resume(throwing: NotesServiceError.scriptExecutionFailed(errorMessage))
                return
            }

            let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
            guard let output = String(data: outputData, encoding: .utf8) else {
                continuation.resume(throwing: NotesServiceError.parsingFailed("Could not decode output"))
                return
            }

            continuation.resume(returning: output)
        }
    }

    // MARK: - Script Building

    private func buildFolderReference(for folderPath: String) -> String {
        let parts = folderPath.components(separatedBy: "/")
        var ref = "folder \"\(parts[0])\" of default account"
        for part in parts.dropFirst() {
            ref = "folder \"\(part)\" of \(ref)"
        }
        return ref
    }

    private func buildReadNotesScript(for folderPath: String) -> String {
        let folderRef = buildFolderReference(for: folderPath)

        return """
        tell application "Notes"
            set targetFolder to \(folderRef)
            set noteList to notes of targetFolder
            set output to ""
            set noteCount to count of noteList

            repeat with i from 1 to noteCount
                set aNote to item i of noteList
                set noteId to id of aNote
                set noteTitle to name of aNote
                set noteBody to body of aNote
                set noteCreated to creation date of aNote
                set noteModified to modification date of aNote

                -- Escape special characters for parsing (body is HTML)
                set escapedBody to my replaceText(noteBody, "\\t", "    ")
                set escapedBody to my replaceText(escapedBody, "<<<RECORD>>>", "")
                set escapedBody to my replaceText(escapedBody, "<<<NEWLINE>>>", "")
                set escapedTitle to my replaceText(noteTitle, "\\t", " ")

                -- Output as tab-separated values
                set output to output & noteId & "\\t" & escapedTitle & "\\t" & escapedBody & "\\t" & noteCreated & "\\t" & noteModified
                if i < noteCount then
                    set output to output & "<<<RECORD>>>"
                end if
            end repeat

            return output
        end tell

        on replaceText(theText, searchString, replacementString)
            set AppleScript's text item delimiters to searchString
            set theItems to text items of theText
            set AppleScript's text item delimiters to replacementString
            set theText to theItems as text
            set AppleScript's text item delimiters to ""
            return theText
        end replaceText
        """
    }

    // MARK: - Parsing

    private func parseFolders(from output: String) -> [NoteFolder] {
        let records = output.components(separatedBy: "<<<FOLDER>>>")
        return records.compactMap { record -> NoteFolder? in
            let fields = record.components(separatedBy: "\t")
            guard fields.count >= 2 else { return nil }

            let name = fields[0].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }

            let count = Int(fields[1].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0

            return NoteFolder(name: name, path: name, noteCount: count)
        }
    }

    private func parseNotes(from output: String) throws -> [Note] {
        let records = output.components(separatedBy: "<<<RECORD>>>")
        var notes: [Note] = []

        let dateFormatter = ISO8601DateFormatter()
        dateFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        // DEBUG: dump raw notes to disk for inspection
        dumpRawNotes(records)

        for record in records {
            let fields = record.components(separatedBy: "\t")
            guard fields.count >= 5 else { continue }

            let id = fields[0].trimmingCharacters(in: .whitespacesAndNewlines)
            let title = fields[1].trimmingCharacters(in: .whitespacesAndNewlines)
            let body = fields[2].trimmingCharacters(in: .whitespacesAndNewlines)
            let createdStr = fields[3].trimmingCharacters(in: .whitespacesAndNewlines)
            let modifiedStr = fields[4].trimmingCharacters(in: .whitespacesAndNewlines)

            let createdAt = parseAppleScriptDate(createdStr) ?? Date()
            let updatedAt = parseAppleScriptDate(modifiedStr) ?? Date()

            let preview = extractPreview(from: body, title: title)

            let note = Note(
                id: id,
                title: title,
                preview: String(preview.prefix(100)),
                body: body,
                createdAt: dateFormatter.string(from: createdAt),
                updatedAt: dateFormatter.string(from: updatedAt)
            )
            notes.append(note)
        }

        guard !notes.isEmpty else {
            throw NotesServiceError.noNotesFound
        }

        return notes
    }

    /// Write the raw Apple Notes records to disk for debugging link/markup loss
    private func dumpRawNotes(_ rawRecords: [String]) {
        // Use a stable, discoverable temp path so it's easy to locate
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        let base = tmp
            .appendingPathComponent("NotesPublisher-Debug", isDirectory: true)
            .appendingPathComponent("RawNotesDump", isDirectory: true)

        do {
            // Reset the folder each time to avoid stale dumps
            if FileManager.default.fileExists(atPath: base.path) {
                try FileManager.default.removeItem(at: base)
            }
            try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
            for (idx, record) in rawRecords.enumerated() {
                let filename = "note-\(idx + 1).txt"
                let url = base.appendingPathComponent(filename)
                try record.write(to: url, atomically: true, encoding: .utf8)
            }
            print("Raw Notes dumped to: \(base.path)")
        } catch {
            print("Failed to dump raw notes: \(error)")
        }
    }

    private func extractPreview(from html: String, title: String) -> String {
        var text = html
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if text.hasPrefix(title) {
            text = String(text.dropFirst(title.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return String(text.prefix(100))
    }

    private func parseAppleScriptDate(_ dateString: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")

        let formats = [
            "EEEE, MMMM d, yyyy 'at' h:mm:ss a",
            "EEEE, MMMM d, yyyy 'at' HH:mm:ss",
            "yyyy-MM-dd HH:mm:ss Z"
        ]

        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: dateString) {
                return date
            }
        }

        return nil
    }
}

/// Errors from NotesService
enum NotesServiceError: Error, LocalizedError {
    case scriptExecutionFailed(String)
    case parsingFailed(String)
    case noNotesFound
    case folderNotFound(String)

    var errorDescription: String? {
        switch self {
        case .scriptExecutionFailed(let message):
            return "AppleScript execution failed: \(message)"
        case .parsingFailed(let message):
            return "Failed to parse notes: \(message)"
        case .noNotesFound:
            return "No notes found in the selected folder"
        case .folderNotFound(let folder):
            return "Folder not found: \(folder)"
        }
    }
}
#endif
