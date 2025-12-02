import Foundation

/// Generates static HTML for local preview with Apple Notes styling
struct PreviewHTMLGenerator {
    let blogTitle: String
    let blogAuthor: String

    /// Generate a complete static site for preview
    /// - Parameter notes: Notes to include in the preview
    /// - Returns: URL to the generated site directory
    func generateSite(notes: [Note]) throws -> URL {
        let outputDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("notes-preview-\(UUID().uuidString)")

        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

        // Generate single-page app for preview (all notes embedded, JS-based navigation)
        let indexHTML = generateSinglePagePreview(notes: notes)
        try indexHTML.write(to: outputDir.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)

        return outputDir
    }

    // MARK: - Page Generation

    private func generateIndexPage(notes: [Note]) -> String {
        let sortedNotes = notes.sorted { ($0.updatedDate ?? .distantPast) > ($1.updatedDate ?? .distantPast) }

        // Show first note by default
        guard let firstNote = sortedNotes.first else {
            return generateEmptyIndexPage()
        }

        let date = formatDateWithTime(firstNote.updatedDate ?? firstNote.createdDate ?? Date())

        let notesList = sortedNotes.map { note -> String in
            let dayName = formatDayName(note.updatedDate ?? note.createdDate ?? Date())
            let preview = String(note.preview.prefix(60))
            let isSelected = note.id == firstNote.id ? " selected" : ""
            return """
            <a href="notes/\(note.slug)/" class="note-item\(isSelected)">
                <div class="note-title">\(escapeHTML(note.title))</div>
                <div class="note-subtitle"><span class="note-day">\(dayName)</span> \(escapeHTML(preview))</div>
            </a>
            """
        }.joined(separator: "\n")

        return """
        <!DOCTYPE html>
        <html lang="en">
        <head>
            <meta charset="UTF-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <title>\(escapeHTML(blogTitle))</title>
            <link rel="stylesheet" href="styles/main.css">
        </head>
        <body>
            <div class="app-container">
                <aside class="sidebar">
                    <div class="sidebar-header">
                        <div class="sidebar-title">\(escapeHTML(blogTitle))</div>
                        <span class="note-count">\(notes.count) notes</span>
                    </div>
                    <nav class="notes-list">
                        \(notesList)
                    </nav>
                </aside>
                <main class="main-content">
                    <header class="content-header">
                        <span class="content-date">\(date)</span>
                        <div class="search-container">
                            <svg class="search-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                                <circle cx="11" cy="11" r="8"></circle>
                                <path d="m21 21-4.35-4.35"></path>
                            </svg>
                            <input type="search" placeholder="Search" class="search-input" id="search">
                        </div>
                    </header>
                    <article class="content-body">
                        <div class="note-content">
                            \(firstNote.body)
                        </div>
                    </article>
                </main>
            </div>
            <script>
                document.getElementById('search').addEventListener('input', function(e) {
                    const query = e.target.value.toLowerCase();
                    document.querySelectorAll('.note-item').forEach(item => {
                        const title = item.querySelector('.note-title').textContent.toLowerCase();
                        const subtitle = item.querySelector('.note-subtitle').textContent.toLowerCase();
                        item.style.display = (title.includes(query) || subtitle.includes(query)) ? '' : 'none';
                    });
                });
            </script>
        </body>
        </html>
        """
    }

    private func generateEmptyIndexPage() -> String {
        """
        <!DOCTYPE html>
        <html lang="en">
        <head>
            <meta charset="UTF-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <title>\(escapeHTML(blogTitle))</title>
            <link rel="stylesheet" href="styles/main.css">
        </head>
        <body>
            <div class="app-container">
                <aside class="sidebar">
                    <div class="sidebar-header">
                        <div class="sidebar-title">\(escapeHTML(blogTitle))</div>
                        <span class="note-count">0 notes</span>
                    </div>
                </aside>
                <main class="main-content">
                    <div class="welcome-message">
                        <h2>No Notes</h2>
                        <p>No notes found in this folder.</p>
                    </div>
                </main>
            </div>
        </body>
        </html>
        """
    }

    private func generateNotePage(note: Note, allNotes: [Note]) -> String {
        let sortedNotes = allNotes.sorted { ($0.updatedDate ?? .distantPast) > ($1.updatedDate ?? .distantPast) }
        let date = formatDateWithTime(note.updatedDate ?? note.createdDate ?? Date())

        let notesList = sortedNotes.map { n -> String in
            let dayName = formatDayName(n.updatedDate ?? n.createdDate ?? Date())
            let preview = String(n.preview.prefix(60))
            let isSelected = n.id == note.id ? " selected" : ""
            return """
            <a href="../\(n.slug)/" class="note-item\(isSelected)">
                <div class="note-title">\(escapeHTML(n.title))</div>
                <div class="note-subtitle"><span class="note-day">\(dayName)</span> \(escapeHTML(preview))</div>
            </a>
            """
        }.joined(separator: "\n")

        return """
        <!DOCTYPE html>
        <html lang="en">
        <head>
            <meta charset="UTF-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <title>\(escapeHTML(note.title)) - \(escapeHTML(blogTitle))</title>
            <link rel="stylesheet" href="../../styles/main.css">
        </head>
        <body>
            <div class="app-container">
                <aside class="sidebar">
                    <div class="sidebar-header">
                        <a href="../../" class="sidebar-title">\(escapeHTML(blogTitle))</a>
                        <span class="note-count">\(allNotes.count) notes</span>
                    </div>
                    <nav class="notes-list">
                        \(notesList)
                    </nav>
                </aside>
                <main class="main-content">
                    <header class="content-header">
                        <span class="content-date">\(date)</span>
                        <div class="search-container">
                            <svg class="search-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                                <circle cx="11" cy="11" r="8"></circle>
                                <path d="m21 21-4.35-4.35"></path>
                            </svg>
                            <input type="search" placeholder="Search" class="search-input" id="search">
                        </div>
                    </header>
                    <article class="content-body">
                        <div class="note-content">
                            \(note.body)
                        </div>
                    </article>
                </main>
            </div>
            <script>
                document.getElementById('search').addEventListener('input', function(e) {
                    const query = e.target.value.toLowerCase();
                    document.querySelectorAll('.note-item').forEach(item => {
                        const title = item.querySelector('.note-title').textContent.toLowerCase();
                        const subtitle = item.querySelector('.note-subtitle').textContent.toLowerCase();
                        item.style.display = (title.includes(query) || subtitle.includes(query)) ? '' : 'none';
                    });
                });
            </script>
        </body>
        </html>
        """
    }

    // MARK: - Helpers

    private func escapeHTML(_ string: String) -> String {
        string
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    private func formatDateWithTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMMM yyyy 'at' HH:mm"
        return formatter.string(from: date)
    }

    private func formatDayName(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "Today"
        } else if calendar.isDateInYesterday(date) {
            return "Yesterday"
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "EEEE"
            return formatter.string(from: date)
        }
    }

    // MARK: - Single Page Preview

    private func generateSinglePagePreview(notes: [Note]) -> String {
        let sortedNotes = notes.sorted { ($0.updatedDate ?? .distantPast) > ($1.updatedDate ?? .distantPast) }

        guard let firstNote = sortedNotes.first else {
            return generateEmptyIndexPage()
        }

        // Generate sidebar items
        let notesList = sortedNotes.enumerated().map { index, note -> String in
            let dayName = formatDayName(note.updatedDate ?? note.createdDate ?? Date())
            let preview = String(note.preview.prefix(60))
            let isSelected = index == 0 ? " selected" : ""
            return """
            <div class="note-item\(isSelected)" data-note-index="\(index)" onclick="showNote(\(index))">
                <div class="note-title">\(escapeHTML(note.title))</div>
                <div class="note-subtitle"><span class="note-day">\(dayName)</span> \(escapeHTML(preview))</div>
            </div>
            """
        }.joined(separator: "\n")

        // Generate hidden note content divs
        let noteContents = sortedNotes.enumerated().map { index, note -> String in
            let date = formatDateWithTime(note.updatedDate ?? note.createdDate ?? Date())
            let display = index == 0 ? "block" : "none"
            return """
            <div class="note-panel" id="note-\(index)" data-date="\(date)" style="display: \(display);">
                \(note.body)
            </div>
            """
        }.joined(separator: "\n")

        let firstDate = formatDateWithTime(firstNote.updatedDate ?? firstNote.createdDate ?? Date())

        return """
        <!DOCTYPE html>
        <html lang="en">
        <head>
            <meta charset="UTF-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <title>\(escapeHTML(blogTitle))</title>
            <style>\(appleNotesCSS)</style>
        </head>
        <body>
            <div class="app-container">
                <aside class="sidebar">
                    <div class="sidebar-header">
                        <div class="sidebar-title">\(escapeHTML(blogTitle))</div>
                        <span class="note-count">\(notes.count) notes</span>
                    </div>
                    <nav class="notes-list">
                        \(notesList)
                    </nav>
                </aside>
                <main class="main-content">
                    <header class="content-header">
                        <span class="content-date" id="current-date">\(firstDate)</span>
                        <div class="search-container">
                            <svg class="search-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                                <circle cx="11" cy="11" r="8"></circle>
                                <path d="m21 21-4.35-4.35"></path>
                            </svg>
                            <input type="search" placeholder="Search" class="search-input" id="search">
                        </div>
                    </header>
                    <article class="content-body">
                        <div class="note-content">
                            \(noteContents)
                        </div>
                    </article>
                </main>
            </div>
            <script>
                function showNote(index) {
                    // Hide all notes
                    document.querySelectorAll('.note-panel').forEach(p => p.style.display = 'none');
                    // Show selected note
                    const panel = document.getElementById('note-' + index);
                    if (panel) {
                        panel.style.display = 'block';
                        document.getElementById('current-date').textContent = panel.dataset.date;
                    }
                    // Update sidebar selection
                    document.querySelectorAll('.note-item').forEach(item => item.classList.remove('selected'));
                    document.querySelector('[data-note-index="' + index + '"]').classList.add('selected');
                }

                document.getElementById('search').addEventListener('input', function(e) {
                    const query = e.target.value.toLowerCase();
                    document.querySelectorAll('.note-item').forEach(item => {
                        const title = item.querySelector('.note-title').textContent.toLowerCase();
                        const subtitle = item.querySelector('.note-subtitle').textContent.toLowerCase();
                        item.style.display = (title.includes(query) || subtitle.includes(query)) ? '' : 'none';
                    });
                });
            </script>
        </body>
        </html>
        """
    }

    // MARK: - CSS

    private var appleNotesCSS: String {
        """
        :root {
            --color-fill: #f2f2f7;
            --color-fill-secondary: #ffffff;
            --color-label: #1d1d1f;
            --color-label-secondary: #86868b;
            --color-label-tertiary: #aeaeb2;
            --color-link: #0066cc;
            --color-separator: #e5e5e5;
            --selected-row: #F9DF7B;
            --sidebar-width: 280px;
            --content-max-width: 700px;
        }

        @media (prefers-color-scheme: dark) {
            :root {
                --color-fill: #1c1c1e;
                --color-fill-secondary: #2c2c2e;
                --color-label: #f5f5f7;
                --color-label-secondary: #98989d;
                --color-label-tertiary: #636366;
                --color-link: #2997ff;
                --color-separator: #38383a;
                --selected-row: #8B7B2A;
            }
        }

        * {
            margin: 0;
            padding: 0;
            box-sizing: border-box;
        }

        body {
            font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Helvetica Neue", sans-serif;
            font-size: 15px;
            line-height: 1.5;
            color: var(--color-label);
            background: var(--color-fill);
        }

        .app-container {
            display: flex;
            min-height: 100vh;
        }

        /* Sidebar */
        .sidebar {
            width: var(--sidebar-width);
            background: var(--color-fill);
            border-right: 1px solid var(--color-separator);
            display: flex;
            flex-direction: column;
            position: fixed;
            height: 100vh;
            overflow: hidden;
        }

        .sidebar-header {
            padding: 16px 16px 12px;
        }

        .sidebar-title {
            font-size: 22px;
            font-weight: 700;
            color: var(--color-label);
            text-decoration: none;
            display: block;
            margin-bottom: 2px;
        }

        a.sidebar-title:hover {
            color: var(--color-link);
        }

        .note-count {
            font-size: 13px;
            color: var(--color-label-secondary);
        }

        .notes-list {
            flex: 1;
            overflow-y: auto;
            padding: 0 8px;
        }

        .note-item {
            display: block;
            padding: 10px 12px;
            margin-bottom: 2px;
            border-radius: 10px;
            text-decoration: none;
            color: inherit;
            cursor: pointer;
            transition: background-color 0.15s;
        }

        .note-item:hover {
            background: rgba(0, 0, 0, 0.04);
        }

        @media (prefers-color-scheme: dark) {
            .note-item:hover {
                background: rgba(255, 255, 255, 0.06);
            }
        }

        .note-item.selected {
            background: var(--selected-row);
        }

        .note-title {
            font-size: 15px;
            font-weight: 600;
            color: var(--color-label);
            margin-bottom: 3px;
            white-space: nowrap;
            overflow: hidden;
            text-overflow: ellipsis;
        }

        .note-subtitle {
            font-size: 13px;
            color: var(--color-label-secondary);
            white-space: nowrap;
            overflow: hidden;
            text-overflow: ellipsis;
        }

        .note-day {
            font-weight: 500;
            margin-right: 6px;
        }

        /* Main Content */
        .main-content {
            flex: 1;
            margin-left: var(--sidebar-width);
            background: var(--color-fill-secondary);
            min-height: 100vh;
            display: flex;
            flex-direction: column;
        }

        .content-header {
            padding: 10px 20px;
            border-bottom: 1px solid var(--color-separator);
            display: flex;
            align-items: center;
            justify-content: space-between;
            background: var(--color-fill-secondary);
        }

        .content-date {
            font-size: 13px;
            color: var(--color-label-secondary);
        }

        .search-container {
            display: flex;
            align-items: center;
            background: var(--color-fill);
            border-radius: 10px;
            padding: 6px 10px;
        }

        .search-icon {
            color: var(--color-label-tertiary);
            margin-right: 6px;
            flex-shrink: 0;
        }

        .search-input {
            width: 160px;
            padding: 0;
            border: none;
            background: transparent;
            color: var(--color-label);
            font-size: 13px;
            outline: none;
        }

        .search-input::placeholder {
            color: var(--color-label-tertiary);
        }

        .content-body {
            padding: 32px 40px;
            max-width: var(--content-max-width);
            flex: 1;
        }

        .note-content {
            font-size: 16px;
            line-height: 1.65;
            color: var(--color-label);
        }

        .note-content h1 {
            font-size: 28px;
            font-weight: 700;
            margin-bottom: 20px;
            color: var(--color-label);
        }

        .note-content h2 {
            font-size: 22px;
            font-weight: 600;
            margin: 28px 0 14px;
        }

        .note-content h3 {
            font-size: 18px;
            font-weight: 600;
            margin: 24px 0 12px;
        }

        .note-content p {
            margin-bottom: 16px;
        }

        .note-content ul, .note-content ol {
            margin: 16px 0;
            padding-left: 24px;
        }

        .note-content li {
            margin-bottom: 8px;
        }

        .note-content a {
            color: var(--color-link);
            text-decoration: none;
        }

        .note-content a:hover {
            text-decoration: underline;
        }

        .note-content code {
            font-family: "SF Mono", Monaco, monospace;
            font-size: 14px;
            background: var(--color-fill);
            padding: 2px 6px;
            border-radius: 4px;
        }

        .note-content pre {
            background: var(--color-fill);
            padding: 16px;
            border-radius: 8px;
            overflow-x: auto;
            margin: 16px 0;
        }

        .note-content pre code {
            background: none;
            padding: 0;
        }

        .note-content img {
            max-width: 100%;
            height: auto;
            border-radius: 8px;
            margin: 16px 0;
        }

        .note-content blockquote {
            border-left: 3px solid var(--color-separator);
            padding-left: 16px;
            margin: 16px 0;
            color: var(--color-label-secondary);
        }

        .welcome-message {
            display: flex;
            flex-direction: column;
            align-items: center;
            justify-content: center;
            height: 100vh;
            text-align: center;
            color: var(--color-label-secondary);
        }

        .welcome-message h2 {
            font-size: 24px;
            margin-bottom: 8px;
            color: var(--color-label);
        }

        /* Responsive */
        @media (max-width: 768px) {
            .sidebar {
                width: 100%;
                position: relative;
                height: auto;
            }

            .main-content {
                margin-left: 0;
            }

            .app-container {
                flex-direction: column;
            }

            .search-input {
                width: 120px;
            }
        }
        """
    }
}
