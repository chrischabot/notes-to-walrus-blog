import SwiftUI

/// Card displaying a single statistic
struct StatCardView: View {
    let title: String
    let value: String
    let icon: String
    var isLoading: Bool = false

    var body: some View {
        VStack(spacing: Theme.Spacing.sm) {
            Image(systemName: icon)
                .font(.system(size: 24))
                .foregroundStyle(Theme.Colors.textSecondary)

            if isLoading {
                ProgressView()
                    .scaleEffect(0.8)
            } else {
                Text(value)
                    .font(Theme.Typography.statValue)
                    .foregroundStyle(Theme.Colors.textPrimary)
            }

            Text(title)
                .font(Theme.Typography.statLabel)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(Theme.Spacing.lg)
        .cardStyle()
    }
}

#Preview {
    HStack {
        StatCardView(title: "Notes", value: "24", icon: "doc.text")
        StatCardView(title: "Last Changed", value: "2hr ago", icon: "clock")
        StatCardView(title: "Published", value: "Yesterday", icon: "globe")
    }
    .padding()
}
