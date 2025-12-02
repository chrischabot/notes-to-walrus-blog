import SwiftUI

/// Large publish button with state handling
struct PublishButtonView: View {
    let canPublish: Bool
    let isPublishing: Bool
    let publishingState: PublishingState
    let onPublish: () -> Void
    let onReset: () -> Void

    var body: some View {
        VStack(spacing: Theme.Spacing.md) {
            if case .completed(let url, let objectId) = publishingState {
                successView(url: url, objectId: objectId)
            } else if case .failed(let error) = publishingState {
                errorView(error: error)
            } else if isPublishing {
                progressView
            } else {
                publishButton
            }
        }
        .padding(Theme.Spacing.lg)
        .cardStyle()
    }

    private var publishButton: some View {
        Button {
            onPublish()
        } label: {
            HStack {
                Image(systemName: "icloud.and.arrow.up")
                Text("Publish to Walrus")
            }
            .font(Theme.Typography.buttonLabel)
            .frame(maxWidth: .infinity)
            .padding(Theme.Spacing.md)
        }
        .buttonStyle(.borderedProminent)
        .tint(Theme.Colors.link)
        .disabled(!canPublish)
    }

    private var progressView: some View {
        VStack(spacing: Theme.Spacing.lg) {
            // Progress indicator
            ProgressView(value: Double(publishingState.stepNumber), total: Double(PublishingState.totalSteps))
                .progressViewStyle(.linear)
                .tint(Theme.Colors.link)

            // Step indicators
            HStack(spacing: Theme.Spacing.xs) {
                ForEach(1...PublishingState.totalSteps, id: \.self) { step in
                    Circle()
                        .fill(stepColor(for: step))
                        .frame(width: 8, height: 8)
                }
            }

            // Current step description
            HStack {
                ProgressView()
                    .scaleEffect(0.7)
                Text(publishingState.description)
                    .font(Theme.Typography.listPreview)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
    }

    private func stepColor(for step: Int) -> Color {
        if step < publishingState.stepNumber {
            return Theme.Colors.success
        } else if step == publishingState.stepNumber {
            return Theme.Colors.link
        } else {
            return Theme.Colors.divider
        }
    }

    private func successView(url: String?, objectId: String) -> some View {
        VStack(spacing: Theme.Spacing.md) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 48))
                .foregroundStyle(Theme.Colors.success)

            Text("Published Successfully!")
                .font(Theme.Typography.listTitle)
                .foregroundStyle(Theme.Colors.textPrimary)

            // Site URL (if available)
            if let url, let siteUrl = URL(string: url) {
                Link(destination: siteUrl) {
                    HStack {
                        Image(systemName: "globe")
                        Text(shortenUrl(url))
                    }
                    .font(Theme.Typography.noteBody)
                    .foregroundStyle(Theme.Colors.link)
                }
            }

            // Object ID - always shown for SuiNS linking
            VStack(spacing: Theme.Spacing.xs) {
                Text("Object ID (for SuiNS linking)")
                    .font(.caption2)
                    .foregroundStyle(Theme.Colors.textSecondary)
                HStack {
                    Text(shortenObjectId(objectId))
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(Theme.Colors.textSecondary)
                    Button {
                        copyToClipboard(objectId)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.Colors.link)
                }
            }
            .padding(Theme.Spacing.sm)
            .background(Theme.Colors.fillTertiary)
            .cornerRadius(Theme.Layout.cornerRadiusSmall)

            HStack(spacing: Theme.Spacing.md) {
                Button("Copy Object ID") {
                    copyToClipboard(objectId)
                }
                .buttonStyle(.bordered)

                if let url, URL(string: url) != nil {
                    Button("Open Site") {
                        if let siteUrl = URL(string: url) {
                            openURL(siteUrl)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.Colors.link)
                }
            }

            Button("Publish Again") {
                onReset()
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.Colors.textSecondary)
            .padding(.top, Theme.Spacing.sm)
        }
    }

    private func shortenObjectId(_ objectId: String) -> String {
        guard objectId.count > 20 else { return objectId }
        return "\(objectId.prefix(10))...\(objectId.suffix(8))"
    }

    private func errorView(error: PublishingError) -> some View {
        VStack(spacing: Theme.Spacing.md) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundStyle(Theme.Colors.error)

            Text("Publishing Failed")
                .font(Theme.Typography.listTitle)
                .foregroundStyle(Theme.Colors.textPrimary)

            Text(error.localizedDescription)
                .font(Theme.Typography.listPreview)
                .foregroundStyle(Theme.Colors.textSecondary)
                .multilineTextAlignment(.center)

            if let suggestion = error.recoverySuggestion {
                Text(suggestion)
                    .font(Theme.Typography.listPreview)
                    .foregroundStyle(Theme.Colors.link)
            }

            Button("Try Again") {
                onReset()
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.Colors.link)
        }
    }

    private func shortenUrl(_ url: String) -> String {
        // Extract blob ID and show shortened URL
        if let range = url.range(of: "https://") {
            let afterProtocol = url[range.upperBound...]
            if afterProtocol.count > 40 {
                return String(afterProtocol.prefix(20)) + "..." + String(afterProtocol.suffix(15))
            }
        }
        return url
    }

    private func copyToClipboard(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #elseif os(iOS)
        UIPasteboard.general.string = text
        #endif
    }

    private func openURL(_ url: URL) {
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #elseif os(iOS)
        UIApplication.shared.open(url)
        #endif
    }
}

#Preview {
    VStack {
        PublishButtonView(
            canPublish: true,
            isPublishing: false,
            publishingState: .idle,
            onPublish: {},
            onReset: {}
        )

        PublishButtonView(
            canPublish: false,
            isPublishing: true,
            publishingState: .publishingToWalrus,
            onPublish: {},
            onReset: {}
        )

        PublishButtonView(
            canPublish: false,
            isPublishing: false,
            publishingState: .completed(siteUrl: "https://abc123xyz.wal.app", objectId: "0x407a308190eb82b266be9cc28b888d04c5b2e5a503c7d0ffd3f69681ea83b73a"),
            onPublish: {},
            onReset: {}
        )

        PublishButtonView(
            canPublish: false,
            isPublishing: false,
            publishingState: .failed(.insufficientWALBalance(required: "0.5", available: "0.1")),
            onPublish: {},
            onReset: {}
        )
    }
    .padding()
}
