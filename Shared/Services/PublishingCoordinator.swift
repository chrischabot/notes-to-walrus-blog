import Foundation

/// Configuration snapshot taken from @MainActor settings
struct PublishingConfig: Sendable {
    let network: SuiNetwork
    let blogTitle: String
    let blogAuthor: String
    let existingSiteObjectId: String?
}

/// Orchestrates the entire publishing workflow using HTML generation and site-builder CLI
/// The site-builder CLI uses the Sui CLI's wallet configuration for signing transactions
actor PublishingCoordinator {
    private let siteBuilder = SiteBuilderService()

    init(settings: AppSettings) {
        // No dependencies needed - site-builder handles wallet
    }

    /// Publish notes to Walrus Sites
    /// Returns an AsyncStream of publishing states
    @MainActor
    func publish(notes: [Note], settings: AppSettings) async throws -> AsyncStream<PublishingState> {
        // Capture settings on main actor
        let config = PublishingConfig(
            network: settings.network,
            blogTitle: settings.blogTitle,
            blogAuthor: settings.blogAuthor,
            existingSiteObjectId: settings.blogId
        )

        return AsyncStream { continuation in
            Task {
                await self.performPublish(notes: notes, config: config, continuation: continuation)
            }
        }
    }

    private func performPublish(
        notes: [Note],
        config: PublishingConfig,
        continuation: AsyncStream<PublishingState>.Continuation
    ) async {
        var siteDirectory: URL?

        defer {
            // Clean up temp directory
            if let dir = siteDirectory {
                try? FileManager.default.removeItem(at: dir)
            }
        }

        do {
            // Step 1: Validate notes
            continuation.yield(.readingNotes)

            guard !notes.isEmpty else {
                continuation.yield(.failed(.noNotesFound))
                continuation.finish()
                return
            }

            // Step 2: Generate HTML site
            continuation.yield(.generatingHTML)
            let htmlGenerator = HTMLGenerator(
                blogTitle: config.blogTitle,
                blogAuthor: config.blogAuthor
            )
            siteDirectory = try htmlGenerator.generateSite(notes: notes)

            // Step 3: Publish to Walrus using site-builder CLI
            // The site-builder uses the Sui CLI wallet configuration
            continuation.yield(.publishingToWalrus)

            let result: PublishResult
            if let existingObjectId = config.existingSiteObjectId {
                // Update existing site
                try await siteBuilder.update(
                    directory: siteDirectory!,
                    siteObjectId: existingObjectId,
                    network: config.network
                )
                result = PublishResult(
                    siteObjectId: existingObjectId,
                    blobIds: [],
                    url: "https://\(existingObjectId).walrus.site"
                )
            } else {
                // Publish new site
                result = try await siteBuilder.publish(
                    directory: siteDirectory!,
                    network: config.network
                )
            }

            // Step 4: Success!
            continuation.yield(.completed(siteUrl: result.url, objectId: result.siteObjectId))

        } catch let error as PublishingError {
            continuation.yield(.failed(error))
        } catch let error as SiteBuilderError {
            continuation.yield(.failed(.siteBuilderFailed(error.localizedDescription)))
        } catch {
            continuation.yield(.failed(.networkError(error.localizedDescription)))
        }

        continuation.finish()
    }
}
