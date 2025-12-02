import Foundation

/// Generates static HTML files from notes using iCloud Notes styling
/// Creates a Single Page Application (SPA) with client-side routing
struct HTMLGenerator {

    let blogTitle: String
    let blogAuthor: String
    private let appDirs = AppDirectories.shared
    private let imageProcessor = ImageProcessor()

    /// Generate a complete static site from notes
    /// - Parameter notes: Array of notes to convert to HTML
    /// - Returns: URL to the generated site directory
    func generateSite(notes: [Note]) throws -> URL {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("notes-site-\(UUID().uuidString)")

        try generateSite(notes: notes, to: tempDir)
        return tempDir
    }

    /// Generate site to a specific output directory
    /// - Parameters:
    ///   - notes: Array of notes to convert to HTML
    ///   - outputDir: Directory to write the generated files
    func generateSite(notes: [Note], to outputDir: URL) throws {
        // Ensure templates exist
        try appDirs.ensureDirectoriesExist()

        // Create directory structure
        let notesDir = outputDir.appendingPathComponent("notes")
        let imagesDir = outputDir.appendingPathComponent("images")
        try FileManager.default.createDirectory(at: notesDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: imagesDir, withIntermediateDirectories: true)

        // Write CSS file (from templates)
        let cssContent = appDirs.loadCSS()
        let cssPath = outputDir.appendingPathComponent("styles.css")
        try cssContent.write(to: cssPath, atomically: true, encoding: .utf8)

        // Sort notes by date (newest first)
        let sortedNotes = notes.sorted { note1, note2 in
            let date1 = note1.updatedDate ?? Date.distantPast
            let date2 = note2.updatedDate ?? Date.distantPast
            return date1 > date2
        }

        // Track all extracted images (deduplicated by filename/hash)
        var allImages: [String: ExtractedImage] = [:]

        // Process all notes and collect image data
        var processedNotes: [(note: Note, body: String)] = []
        for note in sortedNotes {
            // Process images in note body - use path from root for SPA
            let imageResult = imageProcessor.processAllEmbeddedContent(
                in: note.body,
                imagePathPrefix: "images/"
            )

            // Collect unique images
            for image in imageResult.images {
                allImages[image.filename] = image
            }

            processedNotes.append((note: note, body: imageResult.processedHTML))
        }

        // Write all extracted images
        for (_, image) in allImages {
            let imagePath = imagesDir.appendingPathComponent(image.filename)
            try image.data.write(to: imagePath)
        }

        // Generate main SPA index page with all content embedded
        let indexHTML = generateSPAPage(notes: processedNotes)
        let indexPath = outputDir.appendingPathComponent("index.html")
        try indexHTML.write(to: indexPath, atomically: true, encoding: .utf8)

        // Generate individual note redirect pages for direct URL access
        for (note, _) in processedNotes {
            let noteDir = notesDir.appendingPathComponent(note.slug)
            try FileManager.default.createDirectory(at: noteDir, withIntermediateDirectories: true)
            let redirectHTML = generateRedirectPage(slug: note.slug)
            let notePath = noteDir.appendingPathComponent("index.html")
            try redirectHTML.write(to: notePath, atomically: true, encoding: .utf8)
        }

        // Generate ws-resources.json for Walrus Sites SDK
        let wsResources = generateWsResources()
        let wsResourcesPath = outputDir.appendingPathComponent("ws-resources.json")
        try wsResources.write(to: wsResourcesPath, atomically: true, encoding: .utf8)
    }

    /// Generate to the persistent output directory
    /// - Parameter notes: Array of notes to convert to HTML
    /// - Returns: URL to the output directory
    func generateToOutput(notes: [Note]) throws -> URL {
        try appDirs.clearOutput()
        try generateSite(notes: notes, to: appDirs.outputDirectory)
        return appDirs.outputDirectory
    }

    // MARK: - SPA Page Generation

    /// Generate the main SPA page with all note content embedded
    private func generateSPAPage(notes: [(note: Note, body: String)]) -> String {
        let notesJSON = generateNotesJSON(notes: notes)
        let sidebarHTML = generateSidebarHTML(notes: notes.map { $0.note })
        let firstSlug = notes.first?.note.slug ?? ""

        return """
        <!DOCTYPE html>
        <html lang="en">
        <head>
            <meta charset="UTF-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <meta name="color-scheme" content="light dark">
            <meta name="theme-color" content="#f2f2f7" media="(prefers-color-scheme: light)">
            <meta name="theme-color" content="#1c1c1e" media="(prefers-color-scheme: dark)">
            <title>\(escapeHTML(blogTitle))</title>
            <link rel="stylesheet" href="styles.css">
        </head>
        <body>
            <!-- Top Toolbar -->
            <div class="toolbar">
                <div class="toolbar-left">
                    <div class="traffic-lights">
                        <div class="traffic-light close"></div>
                        <div class="traffic-light minimize"></div>
                        <div class="traffic-light maximize"></div>
                    </div>
                </div>
                <div class="toolbar-center">\(escapeHTML(blogTitle)) — \(notes.count) notes</div>
                <div class="toolbar-right">
                    <div class="search-wrapper">
                        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                            <circle cx="11" cy="11" r="8"></circle>
                            <path d="m21 21-4.35-4.35"></path>
                        </svg>
                        <input type="text" class="search-field" placeholder="Search" id="search-input">
                    </div>
                </div>
            </div>

            <!-- Main Layout: Sidebar + Content -->
            <div class="app-container">
                <div class="sidebar">
                    <div class="note-list" id="note-list">
                        \(sidebarHTML)
                    </div>
                </div>
                <div class="main-content">
                    <div class="content-header">
                        <span class="content-date" id="note-date"></span>
                    </div>
                    <div class="content-body">
                        <h1 id="note-title"></h1>
                        <div class="note-content" id="note-body"></div>
                    </div>
                </div>
            </div>

            <!-- Note Data -->
            <script>
            const NOTES_DATA = \(notesJSON);
            const DEFAULT_SLUG = "\(firstSlug)";

            // Router
            function getSlugFromHash() {
                const hash = window.location.hash.slice(1);
                return hash || DEFAULT_SLUG;
            }

            function navigateToNote(slug) {
                window.location.hash = slug;
            }

            function renderNote(slug) {
                const note = NOTES_DATA[slug];
                if (!note) {
                    // Fallback to first note
                    const firstSlug = Object.keys(NOTES_DATA)[0];
                    if (firstSlug) {
                        navigateToNote(firstSlug);
                    }
                    return;
                }

                // Update content
                document.getElementById('note-title').textContent = note.title;
                document.getElementById('note-date').textContent = note.date;
                document.getElementById('note-body').innerHTML = note.body;
                document.title = note.title + ' — \(escapeJS(blogTitle))';

                // Update active state in sidebar
                document.querySelectorAll('.note-item').forEach(item => {
                    item.classList.remove('active');
                    if (item.dataset.slug === slug) {
                        item.classList.add('active');
                        // Scroll into view if needed
                        item.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
                    }
                });
            }

            // Handle hash changes
            window.addEventListener('hashchange', () => {
                renderNote(getSlugFromHash());
            });

            // Handle sidebar clicks
            document.addEventListener('click', (e) => {
                const noteItem = e.target.closest('.note-item');
                if (noteItem) {
                    e.preventDefault();
                    const slug = noteItem.dataset.slug;
                    navigateToNote(slug);
                }
            });

            // Search functionality
            document.getElementById('search-input').addEventListener('input', (e) => {
                const query = e.target.value.toLowerCase();
                document.querySelectorAll('.note-item').forEach(item => {
                    const title = item.querySelector('.note-title').textContent.toLowerCase();
                    const preview = item.querySelector('.note-preview-text').textContent.toLowerCase();
                    const matches = title.includes(query) || preview.includes(query);
                    item.style.display = matches ? '' : 'none';
                });
                // Show/hide section headers based on visible items
                document.querySelectorAll('.section-header').forEach(header => {
                    let next = header.nextElementSibling;
                    let hasVisible = false;
                    while (next && !next.classList.contains('section-header')) {
                        if (next.classList.contains('note-item') && next.style.display !== 'none') {
                            hasVisible = true;
                            break;
                        }
                        next = next.nextElementSibling;
                    }
                    header.style.display = hasVisible ? '' : 'none';
                });
            });

            // Initial render - handle both DOMContentLoaded and immediate execution
            function init() {
                const slug = getSlugFromHash();
                console.log('Init with slug:', slug, 'Notes:', Object.keys(NOTES_DATA));
                renderNote(slug);
            }

            if (document.readyState === 'loading') {
                document.addEventListener('DOMContentLoaded', init);
            } else {
                // DOM already loaded (e.g., in WKWebView)
                init();
            }
            </script>
        </body>
        </html>
        """
    }

    /// Generate redirect page for individual note URLs
    private func generateRedirectPage(slug: String) -> String {
        return """
        <!DOCTYPE html>
        <html lang="en">
        <head>
            <meta charset="UTF-8">
            <meta http-equiv="refresh" content="0;url=../../index.html#\(slug)">
            <title>Redirecting...</title>
            <script>window.location.href = '../../index.html#\(slug)';</script>
        </head>
        <body>
            <p>Redirecting to <a href="../../index.html#\(slug)">note</a>...</p>
        </body>
        </html>
        """
    }

    /// Generate JSON data for all notes
    private func generateNotesJSON(notes: [(note: Note, body: String)]) -> String {
        var json = "{\n"
        for (index, item) in notes.enumerated() {
            let note = item.note
            let body = item.body
            let dateStr = formatDateWithTime(note.updatedDate)

            // Slug is alphanumeric only, no escaping needed for key
            json += "    \"\(note.slug)\": {\n"
            json += "        \"title\": \"\(escapeJS(note.title))\",\n"
            json += "        \"date\": \"\(escapeJS(dateStr))\",\n"
            json += "        \"preview\": \"\(escapeJS(note.preview))\",\n"
            json += "        \"body\": \"\(escapeJS(body))\"\n"
            json += "    }"
            if index < notes.count - 1 {
                json += ","
            }
            json += "\n"
        }
        json += "}"
        return json
    }

    /// Generate sidebar HTML with note list
    private func generateSidebarHTML(notes: [Note]) -> String {
        var html = ""
        var currentSection = ""

        for note in notes {
            let section = getSectionForDate(note.updatedDate)

            // Add section header if new section
            if section != currentSection {
                currentSection = section
                html += """
                    <div class="section-header">\(section)</div>
                """
            }

            let dateStr = formatShortDate(note.updatedDate)

            // Use slug directly - it's already URL-safe (alphanumeric only)
            html += """
                <a href="#\(note.slug)" class="note-item" data-slug="\(note.slug)">
                    <div class="note-title">\(escapeHTML(note.title))</div>
                    <div class="note-meta">
                        <span class="note-date">\(dateStr)</span>
                        <span class="note-preview-text">\(escapeHTML(note.preview))</span>
                    </div>
                </a>
            """
        }

        return html
    }

    /// Get section name for date (Today, Yesterday, Previous 7 Days, etc.)
    private func getSectionForDate(_ date: Date?) -> String {
        guard let date = date else { return "Other" }
        let calendar = Calendar.current

        if calendar.isDateInToday(date) {
            return "Today"
        } else if calendar.isDateInYesterday(date) {
            return "Yesterday"
        } else if let weekAgo = calendar.date(byAdding: .day, value: -7, to: Date()),
                  date > weekAgo {
            return "Previous 7 Days"
        } else if let monthAgo = calendar.date(byAdding: .month, value: -1, to: Date()),
                  date > monthAgo {
            return "Previous 30 Days"
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "MMMM yyyy"
            return formatter.string(from: date)
        }
    }

    // MARK: - Helpers

    private func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    /// Escape string for JavaScript string literal
    private func escapeJS(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\t", with: "\\t")
            .replacingOccurrences(of: "</", with: "<\\/")
    }

    /// Format date with time for content header (e.g., "27 November 2025 at 16:13")
    private func formatDateWithTime(_ date: Date?) -> String {
        guard let date = date else { return "" }
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMMM yyyy 'at' HH:mm"
        return formatter.string(from: date)
    }

    /// Format date for sidebar (e.g., "Thursday" or "22:06")
    private func formatShortDate(_ date: Date?) -> String {
        guard let date = date else { return "" }
        let calendar = Calendar.current
        let formatter = DateFormatter()

        if calendar.isDateInToday(date) {
            formatter.dateFormat = "HH:mm"
        } else if calendar.isDateInYesterday(date) {
            return "Yesterday"
        } else if calendar.isDate(date, equalTo: Date(), toGranularity: .weekOfYear) {
            formatter.dateFormat = "EEEE"
        } else {
            formatter.dateFormat = "d/M/yy"
        }
        return formatter.string(from: date)
    }

    // MARK: - Walrus Sites Configuration

    /// Generate ws-resources.json for Walrus Sites SDK
    ///
    /// This configures:
    /// - Site name and metadata for on-chain display
    /// - SPA routing (all paths serve index.html)
    /// - Cache headers for optimal performance
    /// - Ignore patterns for build artifacts
    private func generateWsResources() -> String {
        // Build the configuration object
        var config: [String: Any] = [:]

        // Site name (used in Walrus Sites display)
        config["siteName"] = blogTitle

        // Metadata stored on-chain
        config["metadata"] = [
            "creator": blogAuthor,
            "description": "\(blogTitle) - A blog published on Walrus Sites"
        ]

        // SPA routing - serve index.html for all note paths
        // This enables client-side routing without 404s
        config["routes"] = [
            "/notes/*": "/index.html",
            "/notes/**": "/index.html"
        ]

        // HTTP headers for caching
        config["headers"] = [
            // HTML files - short cache, must revalidate
            "/**/*.html": [
                "Cache-Control": "public, max-age=300, must-revalidate"
            ],
            // CSS - longer cache with revalidation
            "/**/*.css": [
                "Cache-Control": "public, max-age=86400, must-revalidate"
            ],
            // Images - long cache (content-addressed)
            "/images/**": [
                "Cache-Control": "public, max-age=31536000, immutable"
            ],
            // Fonts if any
            "/**/*.woff2": [
                "Cache-Control": "public, max-age=31536000, immutable"
            ],
            "/**/*.woff": [
                "Cache-Control": "public, max-age=31536000, immutable"
            ]
        ]

        // Ignore patterns for files that shouldn't be published
        config["ignore"] = [
            ".DS_Store",
            "**/.DS_Store",
            ".git/**",
            ".gitignore",
            "node_modules/**",
            "*.map",
            "*.log"
        ]

        // Serialize to JSON
        do {
            let jsonData = try JSONSerialization.data(
                withJSONObject: config,
                options: [.prettyPrinted, .sortedKeys]
            )
            return String(data: jsonData, encoding: .utf8) ?? "{}"
        } catch {
            // Fallback to minimal config
            return """
            {
              "siteName": "\(blogTitle)"
            }
            """
        }
    }
}
