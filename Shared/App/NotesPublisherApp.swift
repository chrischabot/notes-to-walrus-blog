import SwiftUI
#if os(macOS)
import AppKit
#endif

@main
struct NotesPublisherApp: App {
    @State private var settings = AppSettings()

    #if os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    #endif

    init() {
        #if os(macOS)
        // Activate app to receive keyboard input
        NSApplication.shared.activate(ignoringOtherApps: true)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(settings)
                #if os(macOS)
                .onAppear {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                }
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 700, height: 600)
        #endif

        #if os(macOS)
        Settings {
            SettingsView(settings: settings)
        }
        #endif
    }
}

#if os(macOS)
/// App delegate to handle app lifecycle events
class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillTerminate(_ notification: Notification) {
        // Stop the preview server when app terminates
        Task {
            await PreviewServer.shared.stop()
        }
    }
}
#endif

/// Main content view that adapts to platform
struct ContentView: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        #if os(macOS)
        NavigationStack {
            DashboardView()
        }
        #else
        Text("This app requires macOS to access Apple Notes")
            .padding()
        #endif
    }
}
