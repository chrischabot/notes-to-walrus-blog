import SwiftUI

/// Settings view for network selection and configuration
struct SettingsView: View {
    @Bindable private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    init() {
        // This will be replaced by environment injection
        self._settings = Bindable(wrappedValue: AppSettings())
    }

    init(settings: AppSettings) {
        self._settings = Bindable(wrappedValue: settings)
    }

    var body: some View {
        Form {
            // Network Section
            Section("Network") {
                Picker("Environment", selection: $settings.network) {
                    ForEach(SuiNetwork.allCases, id: \.self) { network in
                        Text(network.displayName).tag(network)
                    }
                }
                .pickerStyle(.segmented)

                if settings.network == .localnet {
                    Text("Using local Sui & Walrus - run 'sui start' and local walrus")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                } else if settings.network == .testnet {
                    Text("Using Sui Testnet - tokens have no real value")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }

            // Blog Configuration Section
            Section("Blog Configuration") {
                HStack {
                    Text("Blog Title")
                    Spacer()
                    TextField("", text: $settings.blogTitle, prompt: Text("Enter blog title"))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 250)
                }

                HStack {
                    Text("Author Name")
                    Spacer()
                    TextField("", text: $settings.blogAuthor, prompt: Text("Enter author name"))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 250)
                }
            }

            // Contract IDs Section
            Section("Contract Configuration") {
                if let packageId = settings.packageId {
                    LabeledContent("Package ID") {
                        Text(truncateId(packageId))
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                } else {
                    LabeledContent("Package ID") {
                        Text("Not configured")
                            .foregroundStyle(Theme.Colors.error)
                    }
                }

                if let blogId = settings.blogId {
                    LabeledContent("Blog ID") {
                        Text(truncateId(blogId))
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                } else {
                    LabeledContent("Blog ID") {
                        Text("Not configured")
                            .foregroundStyle(Theme.Colors.error)
                    }
                }

                Button("Reload from Files") {
                    settings.loadIdsFromFiles()
                }
                .buttonStyle(.bordered)
            }

            // Links Section
            Section("Resources") {
                if let faucetUrl = settings.network.faucetUrl {
                    Link(destination: URL(string: faucetUrl)!) {
                        HStack {
                            Image(systemName: "drop.fill")
                            Text("Sui Faucet")
                            Spacer()
                            Image(systemName: "arrow.up.right")
                        }
                    }
                }

                Link(destination: URL(string: settings.network.walStakeUrl)!) {
                    HStack {
                        Image(systemName: "w.circle.fill")
                        Text("Get WAL Tokens")
                        Spacer()
                        Image(systemName: "arrow.up.right")
                    }
                }

                Link(destination: URL(string: "https://docs.wal.app/")!) {
                    HStack {
                        Image(systemName: "book.fill")
                        Text("Walrus Documentation")
                        Spacer()
                        Image(systemName: "arrow.up.right")
                    }
                }
            }

            // Network Details Section
            Section("Network Details") {
                LabeledContent("RPC URL") {
                    Text(settings.network.rpcUrl)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                LabeledContent("Publisher URL") {
                    Text(settings.network.walrusPublisherUrl)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            // Local Files Section
            Section("Local Files") {
                Button {
                    AppDirectories.shared.openOutputInFinder()
                } label: {
                    HStack {
                        Image(systemName: "folder")
                        Text("Open Output Folder")
                        Spacer()
                        Image(systemName: "arrow.up.forward.square")
                            .foregroundStyle(Theme.Colors.textTertiary)
                    }
                }
                .buttonStyle(.plain)

                Text("Generated HTML files are saved to the Output folder before publishing.")
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }

            // About Section
            Section("About") {
                LabeledContent("Version") {
                    Text("1.0.0")
                        .foregroundStyle(Theme.Colors.textSecondary)
                }

                Link(destination: URL(string: "https://github.com/notes-blog/notes-publisher")!) {
                    HStack {
                        Image(systemName: "chevron.left.forwardslash.chevron.right")
                        Text("Source Code")
                        Spacer()
                        Image(systemName: "arrow.up.right")
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    dismiss()
                }
            }
        }
    }

    private func truncateId(_ id: String) -> String {
        guard id.count > 20 else { return id }
        return "\(id.prefix(10))...\(id.suffix(6))"
    }
}

#Preview {
    SettingsView(settings: AppSettings())
}
