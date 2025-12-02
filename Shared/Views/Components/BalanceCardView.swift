import SwiftUI

/// Card displaying wallet balances (sign in/out handled in toolbar)
struct BalanceCardView: View {
    let walletState: WalletState
    let balance: WalletBalance
    var isLoading: Bool = false
    let isTestnet: Bool
    let onRefresh: () -> Void
    let onGetSui: () -> Void
    let onSwap: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack {
                Image(systemName: walletState.isConnected ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(walletState.isConnected ? Theme.Colors.success : Theme.Colors.textSecondary)

                Text("Wallet")
                    .font(Theme.Typography.listTitle)
                    .foregroundStyle(Theme.Colors.textPrimary)

                if walletState.isConnected {
                    Button {
                        onRefresh()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .help("Refresh balance")
                }

                Spacer()

                // Testnet faucet button (only when connected and on testnet)
                if walletState.isConnected && isTestnet {
                    Button {
                        onGetSui()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "drop.fill")
                            Text("Get SUI")
                        }
                        .font(.caption)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                    .controlSize(.small)
                }
            }

            // Show error message if there's an error
            if case .error(let message) = walletState {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.error)
                    .padding(.top, 4)
            }

            if walletState.isConnected {
                balanceRow
            } else if case .loading = walletState {
                HStack {
                    ProgressView()
                        .scaleEffect(0.8)
                    Text("Connecting...")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            } else {
                Text("Sign in to view your wallet balance")
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .padding(Theme.Spacing.lg)
        .cardStyle()
    }

    @ViewBuilder
    private var balanceRow: some View {
        HStack(spacing: Theme.Spacing.md) {
            if isLoading {
                ProgressView()
                    .scaleEffect(0.7)
            } else {
                balanceItem(label: "SUI", value: balance.formattedSui, sufficient: balance.hasSufficientSui)

                Button {
                    onSwap()
                } label: {
                    Image(systemName: "arrow.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Theme.Colors.link, in: Capsule())
                }
                .buttonStyle(.plain)
                .help("Convert SUI to WAL")

                balanceItem(label: "WAL", value: balance.formattedWal, sufficient: balance.hasSufficientWal)
            }
        }
        .font(Theme.Typography.noteBody)
    }

    private func balanceItem(label: String, value: String, sufficient: Bool) -> some View {
        HStack(spacing: Theme.Spacing.xs) {
            Text(label + ":")
                .foregroundStyle(Theme.Colors.textSecondary)
            Text(value)
                .foregroundStyle(sufficient ? Theme.Colors.textPrimary : Theme.Colors.error)
            if !sufficient {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(Theme.Colors.warning)
                    .font(.caption)
            }
        }
    }
}

#Preview {
    VStack {
        BalanceCardView(
            walletState: .disconnected,
            balance: .zero,
            isTestnet: true,
            onRefresh: {},
            onGetSui: {},
            onSwap: {}
        )

        BalanceCardView(
            walletState: .loading,
            balance: .zero,
            isTestnet: true,
            onRefresh: {},
            onGetSui: {},
            onSwap: {}
        )

        BalanceCardView(
            walletState: .connected(address: "0x1234567890abcdef1234567890abcdef12345678"),
            balance: WalletBalance(sui: 45.23, wal: 12.50),
            isTestnet: true,
            onRefresh: {},
            onGetSui: {},
            onSwap: {}
        )

        BalanceCardView(
            walletState: .error("Connection failed"),
            balance: .zero,
            isTestnet: false,
            onRefresh: {},
            onGetSui: {},
            onSwap: {}
        )
    }
    .padding()
}
