import SwiftUI

/// Design system based on iCloud Notes exact styling
enum Theme {
    // MARK: - Colors (iCloud Notes exact values)

    enum Colors {
        // Background Colors (Light Mode)
        static let windowBackground = Color(hex: "#F2F2F7")
        static let sidebarBackground = Color(hex: "#FBFBFD")
        static let listBackground = Color.white
        static let editorBackground = Color.white
        static let toolbarBackground = Color(hex: "#FBFBFD")

        // Selection (iCloud Notes orange/yellow tint)
        static let notesTint = Color(hex: "#EBB800")
        static let selectedRow = Color(hex: "#EBB800")
        static let selectedRowText = Color.white

        // Text Colors (iCloud Notes exact)
        static let textPrimary = Color.black.opacity(0.88)
        static let textSecondary = Color.black.opacity(0.56)
        static let textTertiary = Color.black.opacity(0.48)
        static let textQuaternary = Color.black.opacity(0.32)

        // System Colors
        static let link = Color(hex: "#0071E3")
        static let systemBlue = Color(hex: "#0071E3")
        static let systemYellow = Color(hex: "#FFCC00")
        static let systemRed = Color(hex: "#E30000")
        static let systemGreen = Color(hex: "#03A10E")
        static let systemOrange = Color(hex: "#FF9500")

        // Fill Colors (opacity-based)
        static let fillPrimary = Color(red: 120/255, green: 120/255, blue: 128/255).opacity(0.2)
        static let fillSecondary = Color(red: 120/255, green: 120/255, blue: 128/255).opacity(0.16)
        static let fillTertiary = Color(red: 118/255, green: 118/255, blue: 128/255).opacity(0.12)
        static let fillQuaternary = Color(red: 120/255, green: 120/255, blue: 128/255).opacity(0.08)

        // Gray Palette
        static let gray1 = Color(hex: "#8E8E93")
        static let gray2 = Color(hex: "#AEAEB2")
        static let gray3 = Color(hex: "#C7C7CC")
        static let gray4 = Color(hex: "#D1D1D6")
        static let gray5 = Color(hex: "#E5E5EA")
        static let gray6 = Color(hex: "#F2F2F7")

        // Separator Colors
        static let divider = Color(hex: "#D1D1D6")
        static let separator = Color(hex: "#D1D1D6")

        // Status Colors
        static let success = Color(hex: "#03A10E")
        static let warning = Color(hex: "#FF9500")
        static let error = Color(hex: "#E30000")

        // Icon Colors
        static let iconDefault = Color.black.opacity(0.56)
        static let iconActive = Color.black.opacity(0.88)

        // Dark Mode variants
        static let darkBackground = Color(hex: "#1D1D1F")
        static let darkSecondaryBackground = Color(hex: "#323236")
        static let darkTertiaryBackground = Color(hex: "#434349")
        static let darkSidebarBackground = Color(hex: "#202023")
        static let darkTextPrimary = Color.white.opacity(0.98)
        static let darkTextSecondary = Color.white.opacity(0.66)
        static let darkTextTertiary = Color.white.opacity(0.5)
        static let darkDivider = Color.black
        static let darkSeparator = Color(hex: "#343436")
    }

    // MARK: - Typography (iCloud Notes exact values)

    enum Typography {
        // Note Detail (Content Area)
        static let noteTitle = Font.system(size: 21, weight: .semibold)
        static let noteBody = Font.system(size: 15, weight: .regular)
        static let noteMetadata = Font.system(size: 14, weight: .regular)

        // Note List Items
        static let listTitle = Font.system(size: 15, weight: .semibold)
        static let listDate = Font.system(size: 14, weight: .regular)
        static let listPreview = Font.system(size: 14, weight: .regular)
        static let listTimestamp = Font.system(size: 13, weight: .regular)

        // Search
        static let searchPlaceholder = Font.system(size: 15, weight: .regular)

        // Sidebar
        static let sidebarSection = Font.system(size: 12, weight: .semibold)
        static let sidebarItem = Font.system(size: 14, weight: .regular)

        // Toolbar
        static let toolbarItem = Font.system(size: 14, weight: .regular)

        // Dashboard/Stats
        static let statValue = Font.system(size: 32, weight: .bold)
        static let statLabel = Font.system(size: 14, weight: .regular)

        // Buttons
        static let buttonLabel = Font.system(size: 14, weight: .semibold)
        static let tilePicker = Font.system(size: 14, weight: .semibold)
    }

    // MARK: - Spacing (iCloud Notes exact values)

    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 14
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 25

        // Specific layout values
        static let listItemPaddingVertical: CGFloat = 14
        static let listItemPaddingHorizontal: CGFloat = 16
        static let sidebarLeftPadding: CGFloat = 16
        static let sidebarItemHeight: CGFloat = 28
        static let listRowHeight: CGFloat = 68
        static let listLeftPadding: CGFloat = 16
        static let listRightPadding: CGFloat = 16
        static let editorSidePadding: CGFloat = 20
        static let editorTopPadding: CGFloat = 15
        static let touchTarget: CGFloat = 44
        static let searchBarHeight: CGFloat = 32
    }

    // MARK: - Layout (iCloud Notes exact values)

    enum Layout {
        static let sidebarWidth: CGFloat = 180
        static let notesListWidth: CGFloat = 320
        static let editorMaxWidth: CGFloat = 640

        // Corner radius (iCloud Notes exact)
        static let cornerRadiusSmall: CGFloat = 6
        static let cornerRadiusMedium: CGFloat = 11
        static let cornerRadiusLarge: CGFloat = 15
        static let cornerRadiusPill: CGFloat = 22
    }

    // MARK: - Shadows (iCloud Notes exact values)

    enum Shadows {
        static let standard = (color: Color.black.opacity(0.16), radius: CGFloat(34), x: CGFloat(0), y: CGFloat(11))
        static let hover = (color: Color.black.opacity(0.16), radius: CGFloat(41), x: CGFloat(20), y: CGFloat(20))
        static let card = (color: Color.black.opacity(0.16), radius: CGFloat(40), x: CGFloat(17), y: CGFloat(20))
        static let subtle = (color: Color.black.opacity(0.05), radius: CGFloat(2), x: CGFloat(0), y: CGFloat(1))
    }

    // MARK: - Animation (iCloud Notes exact values)

    enum Animation {
        static let selectionDuration: Double = 0.2
        static let transitionDuration: Double = 0.25

        static let selection = SwiftUI.Animation.timingCurve(0.32, 0.08, 0.24, 1, duration: selectionDuration)
        static let transition = SwiftUI.Animation.timingCurve(0.32, 0.08, 0.24, 1, duration: transitionDuration)
    }
}

// MARK: - Color Extension

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - View Modifiers

extension View {
    func cardStyle() -> some View {
        self
            .background(Theme.Colors.listBackground)
            .cornerRadius(Theme.Layout.cornerRadiusMedium)
            .shadow(
                color: Theme.Shadows.subtle.color,
                radius: Theme.Shadows.subtle.radius,
                x: Theme.Shadows.subtle.x,
                y: Theme.Shadows.subtle.y
            )
    }

    func selectedRowStyle() -> some View {
        self
            .background(Theme.Colors.selectedRow)
            .cornerRadius(Theme.Layout.cornerRadiusSmall)
    }

    func noteListItemStyle(isSelected: Bool) -> some View {
        self
            .padding(.vertical, Theme.Spacing.listItemPaddingVertical)
            .padding(.horizontal, Theme.Spacing.listItemPaddingHorizontal)
            .background(isSelected ? Theme.Colors.selectedRow : Color.clear)
            .cornerRadius(Theme.Layout.cornerRadiusSmall)
    }
}
