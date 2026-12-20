import SwiftUI

struct DashboardThemeSettingsView: View {
    @AppStorage(DashboardTheme.storageKey) private var dashboardTheme: DashboardTheme = .original

    var body: some View {
        HStack {
            Picker(selection: $dashboardTheme) {
                ForEach(DashboardTheme.allCases) { theme in
                    Text(theme.title, bundle: .module).tag(theme)
                }
            } label: {
                Text("dashboardTheme", bundle: .module)
            }
            .pickerStyle(.menu)

            themeSwatches(dashboardTheme)
        }
    }

    private func themeSwatches(_ theme: DashboardTheme) -> some View {
        HStack(spacing: 3) {
            swatch(theme.canvas, border: theme.border)
            swatch(theme.card, border: theme.border)
            swatch(theme.highlight, border: theme.border)
        }
        .frame(width: 38, height: 12)
        .accessibilityHidden(true)
    }

    private func swatch(_ color: Color, border: Color) -> some View {
        Circle().fill(color)
            .overlay { Circle().strokeBorder(border, lineWidth: 1) }
    }
}
