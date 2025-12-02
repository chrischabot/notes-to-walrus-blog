import SwiftUI
#if os(macOS)
import WebKit

/// WebView wrapper to render HTML content with Apple Notes styling
struct NoteContentView: NSViewRepresentable {
    let html: String
    let title: String

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.preferences.isTextInteractionEnabled = true

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        let styledHTML = wrapWithAppleNotesStyle(html: html, title: title)
        webView.loadHTMLString(styledHTML, baseURL: nil)
    }

    /// Wrap HTML content with Apple Notes-like CSS styling
    private func wrapWithAppleNotesStyle(html: String, title: String) -> String {
        """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset="UTF-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <style>
                :root {
                    --text-primary: rgba(0, 0, 0, 0.88);
                    --text-secondary: rgba(0, 0, 0, 0.56);
                    --text-link: #0071E3;
                    --bg-primary: #ffffff;
                    --border-color: #D1D1D6;
                    --checkbox-checked: #EBB800;
                }

                @media (prefers-color-scheme: dark) {
                    :root {
                        --text-primary: rgba(255, 255, 255, 0.98);
                        --text-secondary: rgba(255, 255, 255, 0.66);
                        --text-link: #009AFF;
                        --bg-primary: #1D1D1F;
                        --border-color: #343436;
                    }
                }

                * {
                    box-sizing: border-box;
                }

                body {
                    font-family: -apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Helvetica Neue', sans-serif;
                    font-size: 15px;
                    line-height: 1.5;
                    color: var(--text-primary);
                    background: var(--bg-primary);
                    padding: 20px 20px;
                    margin: 0;
                    -webkit-font-smoothing: antialiased;
                }

                /* Title - Note title (largest) */
                h1, .note-title {
                    font-size: 21px;
                    font-weight: 600;
                    line-height: 1.3;
                    margin: 0 0 16px 0;
                    letter-spacing: -0.4px;
                }

                /* Heading */
                h2 {
                    font-size: 19px;
                    font-weight: 600;
                    line-height: 1.3;
                    margin: 20px 0 8px 0;
                    letter-spacing: -0.3px;
                }

                /* Subheading */
                h3 {
                    font-size: 17px;
                    font-weight: 600;
                    line-height: 1.35;
                    margin: 16px 0 6px 0;
                    letter-spacing: -0.2px;
                }

                /* Body text */
                p {
                    font-size: 15px;
                    font-weight: 400;
                    line-height: 1.5;
                    margin: 0 0 12px 0;
                }

                /* Smaller headings */
                h4 {
                    font-size: 15px;
                    font-weight: 600;
                    margin: 14px 0 6px 0;
                }

                h5 {
                    font-size: 14px;
                    font-weight: 600;
                    margin: 12px 0 4px 0;
                }

                h6 {
                    font-size: 13px;
                    font-weight: 600;
                    margin: 10px 0 4px 0;
                    color: var(--text-secondary);
                }

                /* Monospaced text */
                code, pre, .monospaced {
                    font-family: 'SF Mono', 'Menlo', 'Monaco', 'Courier New', monospace;
                    font-size: 13px;
                    background: rgba(120, 120, 128, 0.12);
                    border-radius: 4px;
                }

                code {
                    padding: 2px 6px;
                }

                pre {
                    padding: 12px 16px;
                    overflow-x: auto;
                    margin: 12px 0;
                }

                pre code {
                    padding: 0;
                    background: none;
                }

                /* Links */
                a {
                    color: var(--text-link);
                    text-decoration: none;
                }

                a:hover {
                    text-decoration: underline;
                }

                /* Bold & Italic */
                strong, b {
                    font-weight: 600;
                }

                em, i {
                    font-style: italic;
                }

                /* Underline & Strikethrough */
                u {
                    text-decoration: underline;
                }

                s, strike, del {
                    text-decoration: line-through;
                }

                /* Lists - Bullet */
                ul {
                    margin: 8px 0;
                    padding-left: 24px;
                    list-style-type: disc;
                }

                ul ul {
                    list-style-type: circle;
                }

                ul ul ul {
                    list-style-type: square;
                }

                /* Lists - Numbered */
                ol {
                    margin: 8px 0;
                    padding-left: 24px;
                    list-style-type: decimal;
                }

                ol ol {
                    list-style-type: lower-alpha;
                }

                ol ol ol {
                    list-style-type: lower-roman;
                }

                li {
                    margin: 4px 0;
                    line-height: 1.5;
                }

                /* Checklists */
                .checklist {
                    list-style: none;
                    padding-left: 0;
                }

                .checklist li {
                    display: flex;
                    align-items: flex-start;
                    gap: 8px;
                    margin: 6px 0;
                }

                .checklist input[type="checkbox"] {
                    width: 18px;
                    height: 18px;
                    margin-top: 2px;
                    accent-color: var(--checkbox-checked);
                }

                .checklist li.checked {
                    color: var(--text-secondary);
                    text-decoration: line-through;
                }

                /* Tables */
                table {
                    border-collapse: collapse;
                    width: 100%;
                    margin: 12px 0;
                    font-size: 14px;
                }

                th, td {
                    border: 1px solid var(--border-color);
                    padding: 8px 12px;
                    text-align: left;
                }

                th {
                    background: rgba(120, 120, 128, 0.08);
                    font-weight: 600;
                }

                tr:nth-child(even) {
                    background: rgba(120, 120, 128, 0.04);
                }

                /* Blockquote */
                blockquote {
                    margin: 12px 0;
                    padding: 8px 16px;
                    border-left: 3px solid var(--checkbox-checked);
                    background: rgba(120, 120, 128, 0.06);
                    color: var(--text-secondary);
                }

                blockquote p {
                    margin: 0;
                }

                /* Horizontal rule */
                hr {
                    border: none;
                    border-top: 1px solid var(--border-color);
                    margin: 16px 0;
                }

                /* Images */
                img {
                    max-width: 100%;
                    height: auto;
                    border-radius: 6px;
                    margin: 8px 0;
                }

                /* Selection */
                ::selection {
                    background: rgba(235, 184, 0, 0.3);
                }
            </style>
        </head>
        <body>
            <h1 class="note-title">\(escapeHTML(title))</h1>
            \(html)
        </body>
        </html>
        """
    }

    private func escapeHTML(_ string: String) -> String {
        string
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }
}
#endif

#Preview {
    #if os(macOS)
    NoteContentView(
        html: """
        <h2>Heading</h2>
        <h3>Subheading</h3>
        <p>This is <strong>bold</strong> and <em>italic</em> body text with a <a href="#">link</a>.</p>

        <h3>Bullet List</h3>
        <ul>
            <li>First item</li>
            <li>Second item
                <ul>
                    <li>Nested item</li>
                </ul>
            </li>
        </ul>

        <h3>Numbered List</h3>
        <ol>
            <li>Step one</li>
            <li>Step two</li>
            <li>Step three</li>
        </ol>

        <h3>Code</h3>
        <p>Inline <code>code example</code> here.</p>
        <pre><code>func hello() {\n    print("Hello, World!")\n}</code></pre>

        <h3>Table</h3>
        <table>
            <tr><th>Name</th><th>Value</th></tr>
            <tr><td>Alpha</td><td>1</td></tr>
            <tr><td>Beta</td><td>2</td></tr>
        </table>

        <blockquote>This is a blockquote with some quoted text.</blockquote>
        """,
        title: "Sample Note"
    )
    .frame(width: 500, height: 600)
    #else
    Text("macOS only")
    #endif
}
