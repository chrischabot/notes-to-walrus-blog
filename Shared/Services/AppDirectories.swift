import Foundation
#if os(macOS)
import AppKit
#endif

/// Manages app directories for templates and generated output
struct AppDirectories {

    static let shared = AppDirectories()

    /// Application Support directory for Notes Publisher
    var appSupportDirectory: URL {
        let fileManager = FileManager.default
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("NotesPublisher")
    }

    /// Directory for HTML templates
    var templatesDirectory: URL {
        appSupportDirectory.appendingPathComponent("Templates")
    }

    /// Directory for generated HTML output
    var outputDirectory: URL {
        appSupportDirectory.appendingPathComponent("Output")
    }

    /// Ensure all directories exist
    func ensureDirectoriesExist() throws {
        let fileManager = FileManager.default

        try fileManager.createDirectory(at: templatesDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

        // Create default templates if they don't exist
        try createDefaultTemplatesIfNeeded()
    }

    /// Open templates directory in Finder
    func openTemplatesInFinder() {
        try? ensureDirectoriesExist()
        #if os(macOS)
        NSWorkspace.shared.open(templatesDirectory)
        #endif
    }

    /// Open output directory in Finder
    func openOutputInFinder() {
        try? ensureDirectoriesExist()
        #if os(macOS)
        NSWorkspace.shared.open(outputDirectory)
        #endif
    }

    /// Clear output directory
    func clearOutput() throws {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: outputDirectory.path) {
            try fileManager.removeItem(at: outputDirectory)
        }
        try fileManager.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Default Templates

    private func createDefaultTemplatesIfNeeded() throws {
        let fileManager = FileManager.default

        // Create styles.css if it doesn't exist
        let cssPath = templatesDirectory.appendingPathComponent("styles.css")
        if !fileManager.fileExists(atPath: cssPath.path) {
            try DefaultTemplates.css.write(to: cssPath, atomically: true, encoding: .utf8)
        }

        // Create index.html template if it doesn't exist
        let indexPath = templatesDirectory.appendingPathComponent("index.html")
        if !fileManager.fileExists(atPath: indexPath.path) {
            try DefaultTemplates.indexTemplate.write(to: indexPath, atomically: true, encoding: .utf8)
        }

        // Create note.html template if it doesn't exist
        let notePath = templatesDirectory.appendingPathComponent("note.html")
        if !fileManager.fileExists(atPath: notePath.path) {
            try DefaultTemplates.noteTemplate.write(to: notePath, atomically: true, encoding: .utf8)
        }
    }

    /// Load template from file, or return default if file doesn't exist
    func loadTemplate(named name: String) -> String? {
        let path = templatesDirectory.appendingPathComponent(name)
        return try? String(contentsOf: path, encoding: .utf8)
    }

    /// Load CSS from templates directory
    func loadCSS() -> String {
        loadTemplate(named: "styles.css") ?? DefaultTemplates.css
    }

    /// Load index template
    func loadIndexTemplate() -> String {
        loadTemplate(named: "index.html") ?? DefaultTemplates.indexTemplate
    }

    /// Load note template
    func loadNoteTemplate() -> String {
        loadTemplate(named: "note.html") ?? DefaultTemplates.noteTemplate
    }
}

// MARK: - Default Templates

enum DefaultTemplates {

    static let css = """
    /* Apple Notes-style layout - Exact spec from notes_layout.md */
    :root {
        /* Light Mode - from design.md */
        --color-fill: #f2f2f7;
        --color-fill-secondary: #ffffff;
        --color-label: #1d1d1f;
        --color-label-secondary: #86868b;
        --color-link: #0066cc;
        --color-separator: #d2d2d7;

        /* Additional colors from spec */
        --bg-toolbar: rgba(249, 249, 250, 0.96);
        --bg-sidebar: #F7F7F9;
        --bg-selected: #FCEFC2;
        --bg-selected-accent: #E9D79F;
        --text-primary: #1C1C1E;
        --text-secondary: #6E6E73;
        --text-tertiary: #A0A0A5;
        --icon-tint: #6E6E73;
        --link-color: #0A84FF;
        --border-toolbar: rgba(0, 0, 0, 0.06);
        --border-sidebar: rgba(0, 0, 0, 0.05);
        --fill-tertiary: rgba(118, 118, 128, 0.12);
        --table-header-bg: #F2F2F4;
        --table-border: #D1D1D3;
        --blockquote-border: #E0E0E2;
        --search-bg: rgba(229, 229, 234, 0.9);

        /* Traffic light colors */
        --traffic-close: #FF5F57;
        --traffic-minimize: #FEBC2E;
        --traffic-maximize: #28C840;
    }

    @media (prefers-color-scheme: dark) {
        :root {
            --color-fill: #1c1c1e;
            --color-fill-secondary: #1c1c1e;
            --color-label: #f5f5f7;
            --color-label-secondary: #a1a1a6;
            --color-link: #FFD60A;
            --color-separator: #3d3d40;

            --bg-toolbar: rgba(28, 28, 30, 0.96);
            --bg-sidebar: #2c2c2e;
            --bg-selected: #6B5D1F;
            --bg-selected-accent: #8B7A2F;
            --text-primary: #f5f5f7;
            --text-secondary: #98989F;
            --text-tertiary: #6E6E73;
            --icon-tint: #98989F;
            --link-color: #FFD60A;
            --border-toolbar: rgba(255, 255, 255, 0.1);
            --border-sidebar: rgba(255, 255, 255, 0.08);
            --fill-tertiary: rgba(118, 118, 128, 0.24);
            --table-header-bg: #3c3c3e;
            --table-border: #4d4d4f;
            --blockquote-border: #4d4d4f;
            --search-bg: rgba(118, 118, 128, 0.24);
        }
    }

    * { box-sizing: border-box; margin: 0; padding: 0; }

    html, body {
        height: 100%;
        font-family: -apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Helvetica Neue', sans-serif;
        font-size: 15px;
        line-height: 1.5;
        color: var(--text-primary);
        background: var(--color-fill);
        -webkit-font-smoothing: antialiased;
    }

    /* ============================================
       1. TOP TOOLBAR (56-60px height)
       ============================================ */
    .toolbar {
        height: 56px;
        width: 100%;
        background: var(--bg-toolbar);
        border-bottom: 1px solid var(--border-toolbar);
        display: flex;
        align-items: center;
        justify-content: space-between;
        padding: 0 16px;
        flex-shrink: 0;
        backdrop-filter: blur(20px);
        -webkit-backdrop-filter: blur(20px);
    }

    .toolbar-left {
        display: flex;
        align-items: center;
        gap: 12px;
    }

    .traffic-lights {
        display: flex;
        gap: 8px;
        margin-right: 16px;
    }

    .traffic-light {
        width: 12px;
        height: 12px;
        border-radius: 50%;
        box-shadow: inset 0 0 0 0.5px rgba(0, 0, 0, 0.1);
    }

    .traffic-light.close { background: var(--traffic-close); }
    .traffic-light.minimize { background: var(--traffic-minimize); }
    .traffic-light.maximize { background: var(--traffic-maximize); }

    .toolbar-center {
        position: absolute;
        left: 50%;
        transform: translateX(-50%);
        font-size: 15px;
        font-weight: 600;
        color: #3A3A3C;
    }

    @media (prefers-color-scheme: dark) {
        .toolbar-center { color: var(--text-primary); }
    }

    .toolbar-right {
        display: flex;
        align-items: center;
        gap: 12px;
    }

    .toolbar-icon {
        width: 44px;
        height: 44px;
        display: flex;
        align-items: center;
        justify-content: center;
        color: var(--icon-tint);
        cursor: pointer;
        border-radius: 6px;
        transition: color 0.15s, background 0.15s;
    }

    .toolbar-icon:hover {
        color: var(--text-primary);
        background: var(--fill-tertiary);
    }

    .toolbar-icon svg {
        width: 16px;
        height: 16px;
    }

    .search-field {
        background: var(--search-bg);
        border: none;
        border-radius: 10px;
        padding: 6px 12px 6px 32px;
        font-size: 13px;
        color: var(--text-primary);
        width: 180px;
        height: 28px;
        position: relative;
    }

    .search-field::placeholder {
        color: var(--icon-tint);
    }

    .search-wrapper {
        position: relative;
    }

    .search-wrapper svg {
        position: absolute;
        left: 10px;
        top: 50%;
        transform: translateY(-50%);
        width: 14px;
        height: 14px;
        color: var(--icon-tint);
    }

    /* ============================================
       2. MAIN LAYOUT CONTAINER
       ============================================ */
    .app-container {
        display: flex;
        height: calc(100vh - 56px);
        overflow: hidden;
    }

    /* Full height version (no toolbar) */
    .app-container.full-height {
        height: 100vh;
    }

    /* ============================================
       3. LEFT NAVIGATION COLUMN (300-340px)
       ============================================ */
    .sidebar {
        width: 320px;
        min-width: 300px;
        max-width: 340px;
        background: var(--bg-sidebar);
        border-right: 1px solid var(--border-sidebar);
        display: flex;
        flex-direction: column;
        overflow: hidden;
    }

    .sidebar-header {
        padding: 16px 20px;
        border-bottom: 1px solid var(--border-sidebar);
    }

    .sidebar-header h1 {
        font-size: 15px;
        font-weight: 600;
        color: var(--text-primary);
        margin: 0;
    }

    .sidebar-header .note-count {
        font-size: 13px;
        color: var(--text-secondary);
        font-weight: 400;
    }

    .note-list {
        flex: 1;
        overflow-y: auto;
        padding: 8px;
    }

    /* Section Headers (Today, Previous 7 Days, etc.) */
    .section-header {
        font-size: 12px;
        font-weight: 600;
        color: var(--text-secondary);
        padding: 12px 12px 6px 12px;
        margin-top: 4px;
    }

    .section-header:first-child {
        margin-top: 0;
        padding-top: 8px;
    }

    /* Note Row */
    .note-item {
        display: block;
        padding: 8px 12px;
        border-radius: 6px;
        margin-bottom: 2px;
        text-decoration: none;
        color: inherit;
        transition: background 0.12s ease-out;
        position: relative;
    }

    .note-item:hover {
        background: var(--fill-tertiary);
    }

    /* Selected Note Row - Yellow tint with left accent */
    .note-item.active {
        background: var(--bg-selected);
    }

    .note-item.active::before {
        content: '';
        position: absolute;
        left: 0;
        top: 4px;
        bottom: 4px;
        width: 4px;
        background: var(--bg-selected-accent);
        border-radius: 2px;
    }

    .note-item.active .note-title {
        color: #FFFFFF;
    }

    .note-item.active .note-date,
    .note-item.active .note-preview-text {
        color: rgba(255, 255, 255, 0.7);
    }

    @media (prefers-color-scheme: light) {
        .note-item.active .note-title {
            color: #1C1C1E;
        }
        .note-item.active .note-date,
        .note-item.active .note-preview-text {
            color: rgba(0, 0, 0, 0.6);
        }
    }

    .note-title {
        font-size: 15px;
        font-weight: 600;
        margin-bottom: 2px;
        white-space: nowrap;
        overflow: hidden;
        text-overflow: ellipsis;
        color: var(--text-primary);
    }

    .note-meta {
        display: flex;
        align-items: baseline;
        gap: 8px;
    }

    .note-date {
        font-size: 12px;
        color: var(--text-secondary);
        flex-shrink: 0;
    }

    .note-preview-text {
        font-size: 13px;
        color: var(--text-secondary);
        white-space: nowrap;
        overflow: hidden;
        text-overflow: ellipsis;
    }

    /* ============================================
       4. RIGHT CONTENT AREA (Note Rendering)
       ============================================ */
    .main-content {
        flex: 1;
        display: flex;
        flex-direction: column;
        overflow: hidden;
        background: var(--color-fill-secondary);
    }

    /* Date header at top */
    .content-header {
        padding: 24px 40px 12px 40px;
        flex-shrink: 0;
    }

    .content-date {
        font-size: 13px;
        color: var(--text-secondary);
    }

    /* Note body container */
    .content-body {
        flex: 1;
        overflow-y: auto;
        padding: 0 40px 40px 40px;
        max-width: 760px;
    }

    /* Note Title - 24-28px bold */
    .content-body h1 {
        font-size: 26px;
        font-weight: 700;
        line-height: 1.2;
        margin-bottom: 16px;
        color: var(--text-primary);
    }

    /* ============================================
       5. NOTE CONTENT STYLING
       ============================================ */
    .note-content {
        font-size: 15px;
        line-height: 1.5;
        color: var(--text-primary);
    }

    /* Headings per spec */
    .note-content h2 { font-size: 22px; font-weight: 600; margin: 24px 0 12px; }
    .note-content h3 { font-size: 18px; font-weight: 600; margin: 20px 0 10px; }
    .note-content h4 { font-size: 15px; font-weight: 600; margin: 16px 0 8px; }
    .note-content h5 { font-size: 14px; font-weight: 600; margin: 14px 0 6px; }
    .note-content h6 { font-size: 13px; font-weight: 600; margin: 12px 0 4px; color: var(--text-secondary); }

    .note-content p { margin-bottom: 10px; }

    /* Links - Apple blue */
    .note-content a {
        color: var(--link-color);
        text-decoration: none;
    }
    .note-content a:hover { text-decoration: underline; }

    /* Text formatting */
    .note-content strong, .note-content b { font-weight: 600; }
    .note-content em, .note-content i { font-style: italic; }
    .note-content u { text-decoration: underline; }
    .note-content s, .note-content strike, .note-content del { text-decoration: line-through; }

    /* Lists - Bulleted, Dashed, Numbered */
    .note-content ul, .note-content ol {
        margin: 10px 0;
        padding-left: 22px;
    }
    .note-content li { margin: 6px 0; }
    .note-content ul ul { list-style-type: circle; }
    .note-content ul ul ul { list-style-type: square; }
    .note-content ol ol { list-style-type: lower-alpha; }
    .note-content ol ol ol { list-style-type: lower-roman; }

    /* Dashed list */
    .note-content ul.dashed { list-style-type: none; }
    .note-content ul.dashed li::before {
        content: '–';
        margin-right: 8px;
        color: var(--text-secondary);
    }

    /* Block Quote - left border */
    .note-content blockquote {
        margin: 16px 0;
        padding: 0 0 0 14px;
        border-left: 2px solid var(--blockquote-border);
        color: var(--text-secondary);
    }

    /* Code - Monospaced */
    .note-content code {
        font-family: 'SF Mono', SFMono-Regular, Menlo, Monaco, monospace;
        font-size: 14px;
        background: var(--fill-tertiary);
        padding: 2px 6px;
        border-radius: 4px;
    }

    .note-content pre {
        background: var(--fill-tertiary);
        padding: 16px;
        border-radius: 6px;
        overflow-x: auto;
        margin: 16px 0;
    }
    .note-content pre code { background: none; padding: 0; }

    /* Tables */
    .note-content table {
        border-collapse: collapse;
        width: 100%;
        margin: 16px 0;
        font-size: 14px;
    }
    .note-content th, .note-content td {
        border: 1px solid var(--table-border);
        padding: 8px 12px;
        text-align: left;
    }
    .note-content th {
        background: var(--table-header-bg);
        font-weight: 600;
    }

    /* Images - full width, rounded corners */
    .note-content img {
        max-width: 100%;
        height: auto;
        border-radius: 6px;
        margin: 16px 0;
        display: block;
    }

    .note-content hr {
        border: none;
        border-top: 1px solid var(--color-separator);
        margin: 24px 0;
    }

    /* Checklists with circle icons */
    .note-content ul.checklist {
        list-style: none;
        padding-left: 0;
    }
    .note-content ul.checklist li {
        display: flex;
        align-items: flex-start;
        gap: 8px;
        margin: 6px 0;
    }
    .note-content input[type="checkbox"] {
        width: 16px;
        height: 16px;
        accent-color: var(--link-color);
        margin-top: 2px;
        flex-shrink: 0;
    }

    /* ============================================
       6. FOOTER
       ============================================ */
    .site-footer {
        padding: 16px 40px;
        border-top: 1px solid var(--color-separator);
        font-size: 12px;
        color: var(--text-tertiary);
        text-align: center;
        flex-shrink: 0;
    }
    .site-footer a {
        color: var(--link-color);
        text-decoration: none;
    }
    .site-footer a:hover { text-decoration: underline; }

    /* ============================================
       7. MOBILE RESPONSIVE
       ============================================ */
    @media (max-width: 768px) {
        .toolbar {
            padding: 0 12px;
        }
        .traffic-lights {
            display: none;
        }
        .toolbar-center {
            position: static;
            transform: none;
            font-size: 14px;
        }
        .search-field {
            width: 140px;
        }

        .app-container {
            flex-direction: column;
        }
        .sidebar {
            width: 100%;
            max-width: none;
            height: auto;
            max-height: 45vh;
            border-right: none;
            border-bottom: 1px solid var(--color-separator);
        }
        .content-header,
        .content-body {
            padding-left: 20px;
            padding-right: 20px;
        }
        .site-footer {
            padding-left: 20px;
            padding-right: 20px;
        }
    }

    /* ============================================
       8. INDEX PAGE - Single column blog list
       ============================================ */
    .index-page .toolbar-center {
        font-size: 17px;
    }

    .index-page .app-container {
        max-width: 760px;
        margin: 0 auto;
        flex-direction: column;
        height: auto;
        min-height: calc(100vh - 56px);
    }

    .index-page .sidebar {
        width: 100%;
        max-width: none;
        border-right: none;
        background: var(--color-fill-secondary);
    }

    .index-page .note-list {
        padding: 0 20px;
    }

    .index-page .section-header {
        padding-left: 0;
        padding-right: 0;
    }

    .index-page .note-item {
        padding: 16px 0;
        border-radius: 0;
        border-bottom: 1px solid var(--color-separator);
        margin-bottom: 0;
    }

    .index-page .note-item::before {
        display: none;
    }

    .index-page .note-item:hover {
        background: none;
    }

    .index-page .note-title {
        font-size: 17px;
        margin-bottom: 4px;
        white-space: normal;
    }

    .index-page .note-preview-text {
        white-space: normal;
        display: -webkit-box;
        -webkit-line-clamp: 2;
        -webkit-box-orient: vertical;
        overflow: hidden;
    }
    """

    static let indexTemplate = """
    <!DOCTYPE html>
    <html lang="en" class="index-page">
    <head>
        <meta charset="UTF-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <meta name="color-scheme" content="light dark">
        <meta name="theme-color" content="#f2f2f7" media="(prefers-color-scheme: light)">
        <meta name="theme-color" content="#1c1c1e" media="(prefers-color-scheme: dark)">
        <title>{{BLOG_TITLE}}</title>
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
            <div class="toolbar-center">{{BLOG_TITLE}} — {{NOTE_COUNT}} notes</div>
            <div class="toolbar-right">
                <div class="search-wrapper">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                        <circle cx="11" cy="11" r="8"></circle>
                        <path d="m21 21-4.35-4.35"></path>
                    </svg>
                    <input type="text" class="search-field" placeholder="Search" disabled>
                </div>
            </div>
        </div>

        <!-- Main Content -->
        <div class="app-container">
            <div class="sidebar">
                <div class="note-list">
                    {{NOTES_LIST}}
                </div>
            </div>
        </div>

        <footer class="site-footer">
            Published on <a href="https://walrus.site">Walrus</a>
        </footer>
    </body>
    </html>
    """

    static let noteTemplate = """
    <!DOCTYPE html>
    <html lang="en">
    <head>
        <meta charset="UTF-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <meta name="color-scheme" content="light dark">
        <meta name="theme-color" content="#f2f2f7" media="(prefers-color-scheme: light)">
        <meta name="theme-color" content="#1c1c1e" media="(prefers-color-scheme: dark)">
        <title>{{NOTE_TITLE}} — {{BLOG_TITLE}}</title>
        <link rel="stylesheet" href="../../styles.css">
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
            <div class="toolbar-center">{{BLOG_TITLE}} — {{NOTE_COUNT}} notes</div>
            <div class="toolbar-right">
                <div class="search-wrapper">
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
                        <circle cx="11" cy="11" r="8"></circle>
                        <path d="m21 21-4.35-4.35"></path>
                    </svg>
                    <input type="text" class="search-field" placeholder="Search" disabled>
                </div>
            </div>
        </div>

        <!-- Main Layout: Sidebar + Content -->
        <div class="app-container">
            <div class="sidebar">
                <div class="sidebar-header">
                    <h1><a href="../../" style="color: inherit; text-decoration: none;">{{BLOG_TITLE}}</a></h1>
                    <span class="note-count">{{NOTE_COUNT}} notes</span>
                </div>
                <div class="note-list">
                    {{NOTES_LIST}}
                </div>
            </div>
            <div class="main-content">
                <div class="content-header">
                    <span class="content-date">{{NOTE_DATE}}</span>
                </div>
                <div class="content-body">
                    <h1>{{NOTE_TITLE}}</h1>
                    <div class="note-content">
                        {{NOTE_BODY}}
                    </div>
                </div>
                <footer class="site-footer">
                    Published on <a href="https://walrus.site">Walrus</a>
                </footer>
            </div>
        </div>
    </body>
    </html>
    """
}
