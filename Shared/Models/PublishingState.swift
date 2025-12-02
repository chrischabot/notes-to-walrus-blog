import Foundation

/// State machine for the publishing workflow
enum PublishingState: Sendable, Equatable {
    case idle
    case readingNotes
    case generatingHTML
    case indexingSite
    case uploading(progress: Double?, current: Int, total: Int)
    case buildingTransaction(current: Int, total: Int)
    case signingTransaction(current: Int, total: Int)
    case executingTransaction(current: Int, total: Int)
    case publishingToWalrus // Legacy fallback state
    case completed(siteUrl: String?, objectId: String)
    case failed(PublishingError)

    var isInProgress: Bool {
        switch self {
        case .idle, .completed, .failed:
            return false
        default:
            return true
        }
    }

    var stepNumber: Int {
        switch self {
        case .idle: return 0
        case .readingNotes: return 1
        case .generatingHTML: return 2
        case .indexingSite: return 3
        case .uploading: return 4
        case .buildingTransaction: return 5
        case .signingTransaction: return 6
        case .executingTransaction: return 7
        case .publishingToWalrus: return 4
        case .completed: return Self.totalSteps
        case .failed: return -1
        }
    }

    var description: String {
        switch self {
        case .idle:
            return "Ready to publish"
        case .readingNotes:
            return "Reading notes from Apple Notes..."
        case .generatingHTML:
            return "Generating static HTML site..."
        case .indexingSite:
            return "Indexing site files..."
        case .uploading(let progress, let current, let total):
            if let progress {
                let percent = Int(progress * 100)
                return "Uploading to Walrus... \(percent)% (\(current)/\(total))"
            } else {
                return "Uploading to Walrus... (\(current)/\(total))"
            }
        case .buildingTransaction(let current, let total):
            if total > 1 {
                return "Building transaction \(current)/\(total)..."
            }
            return "Building transaction..."
        case .signingTransaction(let current, let total):
            if total > 1 {
                return "Signing transaction \(current)/\(total) with zkLogin..."
            }
            return "Signing transaction with zkLogin..."
        case .executingTransaction(let current, let total):
            if total > 1 {
                return "Executing transaction \(current)/\(total) on Sui..."
            }
            return "Executing transaction on Sui..."
        case .publishingToWalrus:
            return "Publishing to Walrus Sites..." // Legacy fallback
        case .completed(let url, _):
            if let url {
                return "Published! \(url)"
            }
            return "Published!"
        case .failed(let error):
            return "Failed: \(error.localizedDescription)"
        }
    }

    static let totalSteps = 7
}

/// Errors that can occur during publishing
enum PublishingError: Error, LocalizedError, Sendable, Equatable {
    case walletNotConfigured
    case insufficientSUIBalance(required: String, available: String)
    case insufficientWALBalance(required: String, available: String)
    case noNotesFound
    case folderNotFound(String)
    case htmlGenerationFailed(String)
    case siteBuilderFailed(String)
    case networkError(String)

    var errorDescription: String? {
        switch self {
        case .walletNotConfigured:
            return "Sui CLI wallet not configured"
        case .insufficientSUIBalance(let required, let available):
            return "Insufficient SUI balance. Required: \(required), Available: \(available)"
        case .insufficientWALBalance(let required, let available):
            return "Insufficient WAL balance. Required: \(required), Available: \(available)"
        case .noNotesFound:
            return "No notes found in the selected folder"
        case .folderNotFound(let folder):
            return "Folder not found: \(folder)"
        case .htmlGenerationFailed(let message):
            return "Failed to generate HTML: \(message)"
        case .siteBuilderFailed(let message):
            return "Site builder failed: \(message)"
        case .networkError(let message):
            return "Network error: \(message)"
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .walletNotConfigured:
            return "Run: sui client new-address ed25519"
        case .insufficientSUIBalance:
            return "Get testnet SUI from faucet.sui.io"
        case .insufficientWALBalance:
            return "Get WAL tokens from stake-wal.wal.app"
        case .noNotesFound:
            return "Add some notes to the selected folder"
        case .folderNotFound:
            return "Select a different folder"
        case .htmlGenerationFailed, .siteBuilderFailed:
            return "Try again or check your settings"
        case .networkError:
            return "Check your internet connection and try again"
        }
    }
}
