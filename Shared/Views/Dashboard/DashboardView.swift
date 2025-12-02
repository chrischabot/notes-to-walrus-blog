import SwiftUI
#if os(macOS)
import WebKit
#endif

/// Main dashboard view with left sidebar controls and right WebView preview
struct DashboardView: View {
    @Environment(AppSettings.self) private var settings
    @State private var viewModel = DashboardViewModel()
    @State private var showFolderPicker = false
    @State private var showSettings = false
    @State private var availableFolders: [NoteFolder] = []
    @State private var showAddressCopied = false

    private let sidebarWidth: CGFloat = 280

    var body: some View {
        HStack(spacing: 0) {
            // Left sidebar with control boxes
            sidebar
                .frame(width: sidebarWidth)
                .background(Theme.Colors.windowBackground)

            Divider()

            // Right side - WebView preview
            previewArea
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.Colors.windowBackground)
        .onAppear {
            viewModel.configure(settings: settings)
            viewModel.checkForExistingPreview()
            Task {
                await viewModel.loadNotesInfo()
            }
        }
        .sheet(isPresented: $showFolderPicker) {
            FolderSelectionSheet(
                folders: availableFolders,
                selectedFolder: Binding(
                    get: { viewModel.selectedFolder },
                    set: { viewModel.selectFolder($0) }
                )
            )
        }
        .navigationTitle("Notes Publisher")
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    Task {
                        await viewModel.refreshAll()
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help("Refresh All")
            }

            ToolbarItem(placement: .automatic) {
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gear")
                }
                .help("Settings")
            }

            ToolbarItem(placement: .automatic) {
                accountButton
            }
        }
        .sheet(isPresented: $showSettings, onDismiss: {
            Task {
                await viewModel.handleNetworkChange()
            }
        }) {
            NavigationStack {
                SettingsView(settings: settings)
            }
            #if os(macOS)
            .frame(minWidth: 500, minHeight: 500)
            #endif
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        ScrollView {
            VStack(spacing: Theme.Spacing.md) {
                // 1. Wallet Box
                walletBox

                // 2. Notes Folder Box
                notesBox

                // 3. Publish Box
                publishBox
            }
            .padding(Theme.Spacing.md)
        }
    }

    // MARK: - Wallet Box

    private var walletBox: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            // Header
            HStack {
                Image(systemName: "wallet.pass")
                    .foregroundStyle(Theme.Colors.textSecondary)
                Text("Wallet")
                    .font(Theme.Typography.listTitle)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Spacer()
                if settings.network == .testnet {
                    Text("Testnet")
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.2))
                        .foregroundStyle(.orange)
                        .cornerRadius(4)
                }
            }

            Divider()
                .background(Theme.Colors.divider)

            // Balance
            if viewModel.isLoadingBalance {
                HStack {
                    ProgressView()
                        .scaleEffect(0.6)
                    Text("Loading...")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            } else if viewModel.walletState.isConnected {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(viewModel.walletBalance.formattedSui)
                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.Colors.textPrimary)
                        Text("SUI")
                            .font(.caption)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(viewModel.walletBalance.formattedWal)
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.Colors.textSecondary)
                        Text("WAL")
                            .font(.caption2)
                            .foregroundStyle(Theme.Colors.textTertiary)
                    }
                }

                // Buttons - only show when connected
                HStack(spacing: Theme.Spacing.sm) {
                    // Only show Get SUI on testnet/localnet
                    if settings.network != .mainnet {
                        Button {
                            viewModel.openFaucet()
                        } label: {
                            Text("Get SUI")
                                .font(.caption)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(Theme.Colors.textSecondary)
                        .controlSize(.small)
                    }

                    // Swap button - only on testnet
                    if settings.network == .testnet {
                        Button {
                            Task {
                                await viewModel.swapSuiForWal()
                            }
                        } label: {
                            if viewModel.isSwapping {
                                ProgressView()
                                    .scaleEffect(0.6)
                                    .frame(maxWidth: .infinity)
                            } else {
                                Text("Get WAL")
                                    .font(.caption)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .buttonStyle(.bordered)
                        .tint(Theme.Colors.textSecondary)
                        .controlSize(.small)
                        .disabled(viewModel.isSwapping)
                    }
                }

                // Show swap error if any
                if let swapError = viewModel.swapError {
                    Text(swapError)
                        .font(.caption2)
                        .foregroundStyle(Theme.Colors.error)
                        .lineLimit(2)
                }
            } else {
                Text("Sign in to view balance")
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .padding(Theme.Spacing.md)
        .cardStyle()
    }

    // MARK: - Notes Box

    private var notesBox: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            // Header
            HStack {
                Image(systemName: "folder")
                    .foregroundStyle(Theme.Colors.textSecondary)
                Text("Notes")
                    .font(Theme.Typography.listTitle)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Spacer()
            }

            Divider()
                .background(Theme.Colors.divider)

            // Folder and count
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.selectedFolder)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.Colors.textPrimary)
                if viewModel.isLoadingNotes {
                    HStack(spacing: 4) {
                        ProgressView()
                            .scaleEffect(0.5)
                        Text("Loading...")
                            .font(.caption)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                } else {
                    Text("\(viewModel.noteCount) notes")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }

            // Change folder button
            Button {
                Task {
                    await loadFolders()
                }
            } label: {
                Text("Change Folder")
                    .font(.caption)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(Theme.Colors.textSecondary)
            .controlSize(.small)
        }
        .padding(Theme.Spacing.md)
        .cardStyle()
    }

    // MARK: - Publish Box

    private var publishBox: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            // Header
            HStack {
                Image(systemName: "globe")
                    .foregroundStyle(Theme.Colors.textSecondary)
                Text("Publish")
                    .font(Theme.Typography.listTitle)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Spacer()
            }

            Divider()
                .background(Theme.Colors.divider)

            // Publishing state or last published
            if case .completed(let url, let objectId) = viewModel.publishingState {
                publishSuccessContent(url: url, objectId: objectId)
            } else if case .failed(let error) = viewModel.publishingState {
                publishErrorContent(error: error)
            } else if viewModel.publishingState.isInProgress {
                publishProgressContent
            } else if viewModel.isGeneratingPreview {
                // Preview generation in progress
                VStack(spacing: Theme.Spacing.sm) {
                    ProgressView()
                        .scaleEffect(0.8)
                    Text("Generating preview...")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                .frame(maxWidth: .infinity)
            } else {
                // Normal state
                VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                    Text("Last published: \(viewModel.lastPublishedFormatted)")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)

                    // Buttons
                    HStack(spacing: Theme.Spacing.sm) {
                        Button {
                            Task {
                                await viewModel.generatePreview()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "eye")
                                Text("Preview")
                            }
                            .font(.caption)
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(Theme.Colors.textSecondary)
                        .controlSize(.small)
                        .disabled(viewModel.noteCount == 0)

                        Button {
                            Task {
                                await viewModel.publish()
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.up.circle")
                                Text("Publish")
                            }
                            .font(.caption)
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(!viewModel.canPublish)
                    }
                }
            }
        }
        .padding(Theme.Spacing.md)
        .cardStyle()
    }

    private var publishProgressContent: some View {
        VStack(spacing: Theme.Spacing.sm) {
            ProgressView(value: Double(viewModel.publishingState.stepNumber), total: Double(PublishingState.totalSteps))
                .progressViewStyle(.linear)
                .tint(Theme.Colors.link)

            Text(viewModel.publishingState.description)
                .font(.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
    }

    private func publishSuccessContent(url: String?, objectId: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.Colors.success)
                Text("Published!")
                    .font(.caption)
                    .fontWeight(.medium)
            }

            // Object ID for SuiNS linking
            HStack(spacing: 4) {
                Text(shortenObjectId(objectId))
                    .font(.system(.caption2, design: .monospaced))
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

            HStack(spacing: Theme.Spacing.sm) {
                Button("Copy ID") {
                    #if os(macOS)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(objectId, forType: .string)
                    #endif
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                if let url, URL(string: url) != nil {
                    Button("Open") {
                        if let siteUrl = URL(string: url) {
                            #if os(macOS)
                            NSWorkspace.shared.open(siteUrl)
                            #endif
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }

                Button("Done") {
                    viewModel.resetPublishing()
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
    }

    private func shortenObjectId(_ objectId: String) -> String {
        guard objectId.count > 20 else { return objectId }
        return "\(objectId.prefix(10))...\(objectId.suffix(8))"
    }

    private func publishErrorContent(error: PublishingError) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.Colors.error)
                Text("Failed")
                    .font(.caption)
                    .fontWeight(.medium)
            }

            Text(error.localizedDescription)
                .font(.caption2)
                .foregroundStyle(Theme.Colors.textSecondary)
                .lineLimit(2)

            Button("Retry") {
                viewModel.resetPublishing()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    // MARK: - Preview Area

    private var previewArea: some View {
        ZStack {
            // Background with subtle pattern to distinguish from app
            Color(nsColor: .controlBackgroundColor)
                .opacity(0.5)

            // Document-style container
            VStack(spacing: 0) {
                // Preview label
                HStack {
                    Image(systemName: "eye")
                        .font(.caption)
                    Text("Preview")
                        .font(.caption)
                        .fontWeight(.medium)
                    Spacer()
                    if let url = viewModel.previewURL {
                        Text(url.isFileURL ? "Local Preview" : url.absoluteString)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(Theme.Colors.textTertiary)
                    }
                }
                .foregroundStyle(Theme.Colors.textSecondary)
                .padding(.horizontal, Theme.Spacing.sm)
                .padding(.vertical, 6)
                .background(Color(nsColor: .windowBackgroundColor))

                Divider()

                // Preview content
                Group {
                    if let previewURL = viewModel.previewURL {
                        #if os(macOS)
                        WebView(url: previewURL, reloadCounter: viewModel.previewReloadCounter)
                        #else
                        Text("Preview not available on this platform")
                            .foregroundStyle(Theme.Colors.textSecondary)
                        #endif
                    } else {
                        // Placeholder
                        VStack(spacing: Theme.Spacing.md) {
                            Image(systemName: "doc.richtext")
                                .font(.system(size: 48))
                                .foregroundStyle(Theme.Colors.textTertiary)
                            Text("Select a Notes folder and click Preview to view")
                                .font(.body)
                                .foregroundStyle(Theme.Colors.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.white)
                    }
                }
            }
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.1), radius: 8, x: 0, y: 2)
            .padding(Theme.Spacing.lg)
        }
    }

    // MARK: - Account Button

    @ViewBuilder
    private var accountButton: some View {
        switch viewModel.walletState {
        case .disconnected, .error:
            Button {
                Task {
                    await viewModel.signInWithApple()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "apple.logo")
                    Text("Sign In")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.black, in: Capsule())
            }
            .buttonStyle(.plain)

        case .loading:
            ProgressView()
                .scaleEffect(0.7)
                .frame(width: 80)

        case .connected(let address):
            Menu {
                Button {
                    #if os(macOS)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(address, forType: .string)
                    #endif
                    showAddressCopied = true
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        showAddressCopied = false
                    }
                } label: {
                    HStack {
                        Text(viewModel.truncatedAddress ?? address)
                            .font(.system(.caption, design: .monospaced))
                        Image(systemName: showAddressCopied ? "checkmark" : "doc.on.doc")
                    }
                }

                Divider()

                Button(role: .destructive) {
                    Task {
                        await viewModel.signOut()
                    }
                } label: {
                    Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "person.crop.circle.fill")
                    Text(viewModel.truncatedAddress ?? "Connected")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.black, in: Capsule())
            }
            .menuStyle(.borderlessButton)
        }
    }

    // MARK: - Helpers

    private func loadFolders() async {
        #if os(macOS)
        let service = MacNotesService()
        do {
            availableFolders = try await service.fetchFolders()
            showFolderPicker = true
        } catch {
            print("Failed to load folders: \(error)")
        }
        #endif
    }
}

// MARK: - WebView for macOS

#if os(macOS)
import WebKit

struct WebView: NSViewRepresentable {
    let url: URL
    let reloadCounter: Int

    func makeCoordinator() -> Coordinator {
        Coordinator(reloadCounter: reloadCounter)
    }

    final class Coordinator {
        var lastReloadCounter: Int

        init(reloadCounter: Int) {
            self.lastReloadCounter = reloadCounter
        }
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")
        config.preferences.javaScriptEnabled = true

        let webView = WKWebView(frame: .zero, configuration: config)

        // Load the file URL
        if url.isFileURL {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            webView.load(URLRequest(url: url))
        }

        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        let shouldReload = webView.url != url || context.coordinator.lastReloadCounter != reloadCounter
        guard shouldReload else { return }

        context.coordinator.lastReloadCounter = reloadCounter

        if url.isFileURL {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            webView.load(URLRequest(url: url))
        }
    }
}
#endif

#Preview {
    DashboardView()
        .environment(AppSettings())
}
