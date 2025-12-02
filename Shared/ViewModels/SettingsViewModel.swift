import Foundation
import SwiftUI

/// ViewModel for settings (minimal, most state is in AppSettings)
@MainActor
@Observable
final class SettingsViewModel {
    var showingReloadConfirmation = false

    func reloadConfiguration(settings: AppSettings) {
        settings.loadIdsFromFiles()
    }
}
