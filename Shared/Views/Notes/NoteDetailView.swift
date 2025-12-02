import SwiftUI

/// Right pane showing note content - styled like iCloud Notes
struct NoteDetailView: View {
    let note: Note?
    let walletState: WalletState
    let balance: WalletBalance
    let isLoadingBalance: Bool
    let isTestnet: Bool
    let publishingState: PublishingState
    let canPublish: Bool
    let onRefreshBalance: () -> Void
    let onGetSui: () -> Void
    let onSwap: () -> Void
    let onGeneratePreview: () -> Void
    let onPublish: () -> Void
    let onResetPublishing: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Toolbar area with lock icon (like iCloud Notes)
            toolbarArea

            Divider()
                .foregroundStyle(Theme.Colors.separator)

            // Main content area
            if let note = note {
                #if os(macOS)
                NoteContentView(html: note.body, title: note.title)
                #else
                ScrollView {
                    Text(note.title)
                        .font(Theme.Typography.noteTitle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                #endif
            } else {
                Spacer()
                Text("Select a note")
                    .font(Theme.Typography.noteBody)
                    .foregroundStyle(Theme.Colors.textTertiary)
                Spacer()
            }

            Divider()
                .foregroundStyle(Theme.Colors.separator)

            // Publishing area at bottom
            publishingArea
        }
        .background(Theme.Colors.editorBackground)
    }

    // MARK: - Toolbar

    private var toolbarArea: some View {
        HStack {
            Spacer()

            // Lock icon (decorative, like iCloud Notes)
            Image(systemName: "lock")
                .font(.system(size: 14))
                .foregroundStyle(Theme.Colors.textTertiary)
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, 10)
    }

    // MARK: - Publishing Area

    private var publishingArea: some View {
        VStack(spacing: Theme.Spacing.md) {
            // Show publishing progress/result states
            if case .completed(let url, let objectId) = publishingState {
                publishSuccessView(url: url, objectId: objectId)
            } else if case .failed(let error) = publishingState {
                publishErrorView(error: error)
            } else if publishingState.isInProgress {
                publishProgressView
            } else {
                // Wallet status and actions
                walletStatusRow

                // Action buttons
                actionButtons
            }
        }
        .padding(Theme.Spacing.lg)
        .background(Theme.Colors.sidebarBackground)
    }

    private var walletStatusRow: some View {
        HStack(spacing: Theme.Spacing.md) {
            // Connection status
            HStack(spacing: 6) {
                Circle()
                    .fill(walletState.isConnected ? Theme.Colors.success : Theme.Colors.gray3)
                    .frame(width: 8, height: 8)

                Text(walletState.isConnected ? "Connected" : "Not connected")
                    .font(Theme.Typography.listPreview)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }

            Spacer()

            if walletState.isConnected {
                // Balances
                if isLoadingBalance {
                    ProgressView()
                        .scaleEffect(0.6)
                } else {
                    HStack(spacing: Theme.Spacing.sm) {
                        balanceLabel("SUI", balance.formattedSui, balance.hasSufficientSui)

                        Button {
                            onSwap()
                        } label: {
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Theme.Colors.link, in: Capsule())
                        }
                        .buttonStyle(.plain)

                        balanceLabel("WAL", balance.formattedWal, balance.hasSufficientWal)
                    }
                }

                // Testnet faucet
                if isTestnet {
                    Button {
                        onGetSui()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "drop.fill")
                            Text("Get SUI")
                        }
                        .font(.system(size: 11, weight: .medium))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                    .controlSize(.small)
                }

                // Refresh
                Button {
                    onRefreshBalance()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func balanceLabel(_ label: String, _ value: String, _ sufficient: Bool) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.Colors.textSecondary)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(sufficient ? Theme.Colors.textPrimary : Theme.Colors.error)
        }
    }

    private var actionButtons: some View {
        HStack(spacing: Theme.Spacing.md) {
            Button {
                onGeneratePreview()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "eye")
                    Text("Preview")
                }
                .font(Theme.Typography.buttonLabel)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .buttonStyle(.bordered)
            .tint(Theme.Colors.link)
            .disabled(note == nil)

            Button {
                onPublish()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "globe")
                    Text("Publish")
                }
                .font(Theme.Typography.buttonLabel)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.Colors.notesTint)
            .disabled(!canPublish)
        }
    }

    private var publishProgressView: some View {
        VStack(spacing: Theme.Spacing.sm) {
            ProgressView(value: Double(publishingState.stepNumber), total: Double(PublishingState.totalSteps))
                .progressViewStyle(.linear)
                .tint(Theme.Colors.notesTint)

            HStack(spacing: 8) {
                ProgressView()
                    .scaleEffect(0.6)
                Text(publishingState.description)
                    .font(Theme.Typography.listPreview)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
    }

    private func publishSuccessView(url: String?, objectId: String) -> some View {
        VStack(spacing: Theme.Spacing.sm) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.Colors.success)
                Text("Published!")
                    .font(Theme.Typography.listTitle)
            }

            // Site URL (if available)
            if let url, let siteUrl = URL(string: url) {
                Link(destination: siteUrl) {
                    Text(url.count > 50 ? String(url.prefix(25)) + "..." + String(url.suffix(20)) : url)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(Theme.Colors.link)
                }
            }

            // Object ID for SuiNS linking
            VStack(spacing: 4) {
                Text("Object ID (for SuiNS)")
                    .font(.caption2)
                    .foregroundStyle(Theme.Colors.textSecondary)
                HStack(spacing: 4) {
                    Text(objectId.count > 24 ? String(objectId.prefix(10)) + "..." + String(objectId.suffix(8)) : objectId)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.Colors.textSecondary)
                    Button {
                        #if os(macOS)
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(objectId, forType: .string)
                        #endif
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.caption2)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.Colors.link)
                }
            }
            .padding(8)
            .background(Theme.Colors.fillTertiary)
            .cornerRadius(6)

            HStack(spacing: Theme.Spacing.md) {
                Button("Copy ID") {
                    #if os(macOS)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(objectId, forType: .string)
                    #endif
                }
                .buttonStyle(.bordered)

                Button("Done") {
                    onResetPublishing()
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.Colors.notesTint)
            }
        }
    }

    private func publishErrorView(error: PublishingError) -> some View {
        VStack(spacing: Theme.Spacing.sm) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.Colors.error)
                Text("Failed")
                    .font(Theme.Typography.listTitle)
            }

            Text(error.localizedDescription)
                .font(.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
                .multilineTextAlignment(.center)

            Button("Try Again") {
                onResetPublishing()
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.Colors.notesTint)
        }
    }
}

#Preview {
    NoteDetailView(
        note: Note(
            id: "1",
            title: "Sample Note",
            preview: "Preview text",
            body: "<p>Hello <strong>world</strong>!</p>",
            createdAt: ISO8601DateFormatter().string(from: Date()),
            updatedAt: ISO8601DateFormatter().string(from: Date())
        ),
        walletState: .connected(address: "0x123...abc"),
        balance: WalletBalance(sui: 10.5, wal: 5.25),
        isLoadingBalance: false,
        isTestnet: true,
        publishingState: .idle,
        canPublish: true,
        onRefreshBalance: {},
        onGetSui: {},
        onSwap: {},
        onGeneratePreview: {},
        onPublish: {},
        onResetPublishing: {}
    )
    .frame(width: 500, height: 600)
}
