import Foundation
import SwiftUI
import AuthenticationServices

/// Wallet connection state
enum WalletState: Sendable, Equatable {
    case disconnected
    case loading
    case connected(address: String)
    case error(String)

    var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }

    var address: String? {
        if case .connected(let addr) = self {
            return addr
        }
        return nil
    }
}

/// ViewModel for the Dashboard view
@MainActor
@Observable
final class DashboardViewModel {
    // MARK: - State

    var notes: [Note] = []
    var noteCount: Int = 0
    var lastModified: Date?
    var lastPublished: Date?
    var walletState: WalletState = .disconnected
    var walletBalance: WalletBalance = .zero
    var selectedFolder: String = "Blog"
    var selectedNote: Note?
    var searchText: String = ""
    var publishingState: PublishingState = .idle
    var isLoadingNotes: Bool = false
    var isLoadingBalance: Bool = false
    var errorMessage: String?
    var previewURL: URL?
    var isGeneratingPreview: Bool = false
    var isSwapping: Bool = false
    var swapError: String?

    /// Filtered notes based on search text
    var filteredNotes: [Note] {
        if searchText.isEmpty {
            return notes
        }
        return notes.filter { note in
            note.title.localizedCaseInsensitiveContains(searchText) ||
            note.preview.localizedCaseInsensitiveContains(searchText)
        }
    }

    // MARK: - Dependencies

    private var settings: AppSettings?
    private var currentNetwork: SuiNetwork?
    #if os(macOS)
    private let notesService = MacNotesService()
    #endif
    private let enokiService = EnokiService()
    private let appleSignIn = AppleSignInCoordinator()
    private let sitePublisher = SitePublisherServiceV2()
    private let swapService = SwapService()
    private let previewServer = PreviewServer.shared

    /// Counter to force WebView reload
    var previewReloadCounter: Int = 0

    // MARK: - Initialization

    func configure(settings: AppSettings) {
        self.settings = settings
        self.selectedFolder = settings.notesFolderPath
        self.currentNetwork = settings.network

        // Configure Enoki with the current network
        Task {
            await enokiService.configure(network: settings.network)
            await restoreSession()
        }
    }

    /// Handle network change - must sign out and reconfigure
    func handleNetworkChange() async {
        guard let settings else { return }

        // Check if network actually changed
        if currentNetwork == settings.network {
            return
        }

        currentNetwork = settings.network

        // Sign out since zkLogin addresses are network-specific
        await signOut()

        // Reconfigure Enoki for new network
        await enokiService.configure(network: settings.network)

        // Reload wallet balance will be triggered after sign-in
    }

    // MARK: - Notes

    func loadNotesInfo() async {
        isLoadingNotes = true
        errorMessage = nil

        do {
            #if os(macOS)
            notes = try await notesService.readNotes(from: selectedFolder)
            noteCount = notes.count
            lastModified = notes.compactMap { $0.updatedDate }.max()
            // Select first note if none selected
            if selectedNote == nil, let first = notes.first {
                selectedNote = first
            }
            #endif
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoadingNotes = false
    }

    func selectFolder(_ folder: String) {
        selectedFolder = folder
        settings?.notesFolderPath = folder
        Task {
            await loadNotesInfo()
        }
    }

    // MARK: - Wallet / Authentication

    /// Try to restore a previous Enoki session
    private func restoreSession() async {
        walletState = .loading

        if let address = try? await enokiService.restoreSession() {
            walletState = .connected(address: address)
            await loadWalletBalance()
        } else {
            walletState = .disconnected
        }
    }

    /// Sign in with Apple using Enoki zkLogin
    func signInWithApple() async {
        walletState = .loading

        do {
            // Step 1: Start login to get nonce
            let loginStart = try await enokiService.startLogin()

            // Step 2: Sign in with Apple using the nonce
            let jwt = try await appleSignIn.signIn(withNonce: loginStart.nonce, anchor: nil)

            // Step 3: Complete login with Enoki
            let address = try await enokiService.completeLogin(jwt: jwt)

            walletState = .connected(address: address)
            await loadWalletBalance()
        } catch let error as EnokiError {
            walletState = .error(error.localizedDescription)
        } catch {
            walletState = .error("Sign-in failed: \(error.localizedDescription)")
        }
    }

    /// Sign out
    func signOut() async {
        await enokiService.signOut()
        walletState = .disconnected
        walletBalance = .zero
    }

    /// Refresh wallet balance
    func refreshWallet() async {
        await loadWalletBalance()
    }

    /// Get truncated address for display
    var truncatedAddress: String? {
        guard let address = walletState.address else { return nil }
        return truncateAddress(address)
    }

    /// Truncate address for display (e.g., "0x1234...abcd")
    private func truncateAddress(_ address: String) -> String {
        guard address.count > 12 else { return address }
        return "\(address.prefix(8))...\(address.suffix(4))"
    }

    // MARK: - Balance

    func loadWalletBalance() async {
        guard case .connected(let address) = walletState,
              let settings else { return }

        isLoadingBalance = true

        do {
            let suiService = SuiService(network: settings.network)
            walletBalance = try await suiService.getBalances(for: address)
        } catch {
            print("Failed to load balance: \(error)")
        }

        isLoadingBalance = false
    }

    // MARK: - Publishing

    func publish() async {
        guard let settings else {
            errorMessage = "Settings not configured"
            return
        }

        guard case .connected = walletState else {
            errorMessage = "Sign in with Apple before publishing"
            return
        }

        do {
            publishingState = .readingNotes

            #if os(macOS)
            let notes = try await notesService.readNotes(from: selectedFolder)
            #else
            let notes: [Note] = []
            #endif
            guard !notes.isEmpty else {
                publishingState = .failed(.noNotesFound)
                return
            }

            publishingState = .generatingHTML

            // Generate site with ws-resources.json included
            let generator = HTMLGenerator(
                blogTitle: settings.blogTitle,
                blogAuthor: settings.blogAuthor
            )
            let siteDirectory = try generator.generateSite(notes: notes)
            defer { try? FileManager.default.removeItem(at: siteDirectory) }

            let siteName = settings.blogTitle.isEmpty ? "Notes Blog" : settings.blogTitle

            // Progress handler for new SDK
            let progressHandler: @Sendable (SitePublishProgressV2) -> Void = { [weak self] progress in
                Task { @MainActor in
                    guard let self else { return }
                    switch progress {
                    case .indexing:
                        self.publishingState = .indexingSite
                    case .uploading(let current, let total, _):
                        let ratio = total > 0 ? Double(current) / Double(total) : nil
                        self.publishingState = .uploading(progress: ratio, current: current, total: total)
                    case .buildingTransaction(let index, let total):
                        self.publishingState = .buildingTransaction(current: index, total: total)
                    case .signing(let index, let total):
                        self.publishingState = .signingTransaction(current: index, total: total)
                    case .executing(let index, let total):
                        self.publishingState = .executingTransaction(current: index, total: total)
                    case .complete:
                        // Will be handled by result
                        break
                    }
                }
            }

            // Publish using new SDK
            let result = try await sitePublisher.publishSite(
                directoryURL: siteDirectory,
                siteName: siteName,
                epochs: 5,
                permanent: false,
                network: settings.network,
                enokiService: enokiService,
                existingSiteObjectId: settings.blogId,
                progressHandler: progressHandler
            )

            // Save site object ID for future updates
            settings.blogId = result.siteObjectId
            lastPublished = Date()
            publishingState = .completed(siteUrl: result.siteURL, objectId: result.siteObjectId)

        } catch let publishError as SitePublishErrorV2 {
            publishingState = .failed(.networkError(publishError.localizedDescription))
        } catch let enokiError as EnokiError {
            publishingState = .failed(.networkError(enokiError.localizedDescription))
        } catch {
            publishingState = .failed(.networkError(error.localizedDescription))
        }
    }

    func resetPublishing() {
        publishingState = .idle
        errorMessage = nil
    }

    // MARK: - Generate Preview

    /// Check if there's an existing preview server running
    func checkForExistingPreview() {
        Task {
            if await previewServer.isRunning, let url = await previewServer.previewURL {
                previewURL = url
            }
        }
    }

    /// Generate HTML preview and serve via local preview server
    func generatePreview() async {
        guard let settings else {
            errorMessage = "Settings not configured"
            return
        }

        do {
            isGeneratingPreview = true
            errorMessage = nil

            #if os(macOS)
            let notes = try await notesService.readNotes(from: selectedFolder)
            #else
            let notes: [Note] = []
            #endif

            guard !notes.isEmpty else {
                isGeneratingPreview = false
                errorMessage = "No notes found in selected folder"
                return
            }

            // Generate static HTML preview
            let generator = PreviewHTMLGenerator(
                blogTitle: settings.blogTitle.isEmpty ? "My Notes" : settings.blogTitle,
                blogAuthor: settings.blogAuthor.isEmpty ? "Notes Publisher" : settings.blogAuthor
            )

            let siteDirectory = try generator.generateSite(notes: notes)

            // Start or restart the preview server
            let serverURL = try await previewServer.start(servingDirectory: siteDirectory)

            // Update the preview URL and trigger reload
            previewURL = serverURL
            previewReloadCounter += 1

            isGeneratingPreview = false
        } catch {
            isGeneratingPreview = false
            errorMessage = "Failed to generate preview: \(error.localizedDescription)"
        }
    }

    /// Refresh all data (notes, wallet balance, etc.)
    func refreshAll() async {
        await loadNotesInfo()
        if walletState.isConnected {
            await loadWalletBalance()
        }
        // Regenerate preview if one exists
        if previewURL != nil {
            await generatePreview()
        }
    }

    // MARK: - External Links

    func openFaucet() {
        guard let settings, let baseUrlString = settings.network.faucetUrl else { return }

        // Add wallet address as query parameter if connected
        var urlString = baseUrlString
        if let address = walletState.address {
            urlString += "?address=\(address)"
        }

        guard let url = URL(string: urlString) else { return }
        openURL(url)
    }

    func openWalStake() {
        guard let settings,
              let url = URL(string: settings.network.walStakeUrl) else { return }
        openURL(url)
    }

    /// Swap SUI for WAL using Walrus testnet exchange
    func swapSuiForWal(amountSui: Double = 0.5) async {
        guard let settings else {
            swapError = "Settings not configured"
            return
        }

        guard settings.network == .testnet else {
            swapError = "Swap is only available on testnet"
            return
        }

        guard walletState.isConnected else {
            swapError = "Please sign in first"
            return
        }

        isSwapping = true
        swapError = nil

        do {
            // Convert SUI to MIST (1 SUI = 1_000_000_000 MIST)
            let amountMist = Int(amountSui * 1_000_000_000)

            let result = try await swapService.swapSuiForWal(
                amountMist: amountMist,
                network: settings.network,
                enokiService: enokiService
            )

            print("Swap successful! Digest: \(result.transactionDigest)")
            print("Swapped \(SwapService.formatSui(result.suiAmount)) for ~\(SwapService.formatWal(result.estimatedWalAmount))")

            // Brief delay to let the indexer catch up, then refresh balance
            try? await Task.sleep(for: .seconds(1.5))
            await loadWalletBalance()
        } catch {
            swapError = error.localizedDescription
        }

        isSwapping = false
    }

    func openSuiDocs() {
        if let url = URL(string: "https://docs.sui.io/guides/developer/getting-started/sui-install") {
            openURL(url)
        }
    }

    private func openURL(_ url: URL) {
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #elseif os(iOS)
        UIApplication.shared.open(url)
        #endif
    }

    // MARK: - Computed Properties

    var canPublish: Bool {
        walletState.isConnected &&
        noteCount > 0 &&
        walletBalance.hasSufficientSui &&
        walletBalance.hasSufficientWal &&
        !publishingState.isInProgress
    }

    var lastModifiedFormatted: String {
        guard let date = lastModified else { return "Never" }
        return formatRelativeDate(date)
    }

    var lastPublishedFormatted: String {
        guard let date = lastPublished else { return "Never" }
        return formatRelativeDate(date)
    }

    private func formatRelativeDate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
