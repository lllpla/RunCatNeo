import AppKit
import SwiftUI
import SystemInfoKit

enum DashboardTheme: String, CaseIterable, Identifiable {
    case original
    case ocean
    case forest
    case violet
    case graphite

    static let storageKey = "dashboardTheme"

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .original: "themeOriginal"
        case .ocean: "themeOcean"
        case .forest: "themeForest"
        case .violet: "themeViolet"
        case .graphite: "themeGraphite"
        }
    }

    var canvas: Color { colors?.canvas.color ?? Color(.dashboardCanvas) }
    var card: Color { colors?.card.color ?? Color(.dashboardCard) }
    var ink: Color { colors?.ink.color ?? Color(.dashboardInk) }
    var border: Color { colors?.border.color ?? Color(.dashboardBorder) }
    var highlight: Color { accent(index: 0).color }

    func accent(for type: SystemInfoType) -> MetricAccent {
        let index = switch type {
        case .storage: 0
        case .battery: 1
        case .memory: 2
        case .network: 3
        case .cpu: 4
        }
        return accent(index: index)
    }

    func accent(index: Int) -> MetricAccent {
        guard let accents = colors?.accents else { return .of(index: index) }
        let color = accents[index % accents.count].color
        return MetricAccent(color: color, tint: color.opacity(0.14))
    }

    private var colors: Palette? {
        switch self {
        case .original: nil
        case .ocean: Self.oceanColors
        case .forest: Self.forestColors
        case .violet: Self.violetColors
        case .graphite: Self.graphiteColors
        }
    }

    private struct AdaptiveColor {
        let light: UInt32
        let dark: UInt32

        init(_ light: UInt32, _ dark: UInt32) {
            self.light = light
            self.dark = dark
        }

        var color: Color {
            Color(nsColor: NSColor(name: nil) { appearance in
                let value = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
                return NSColor(
                    srgbRed: CGFloat((value >> 16) & 0xff) / 255,
                    green: CGFloat((value >> 8) & 0xff) / 255,
                    blue: CGFloat(value & 0xff) / 255,
                    alpha: 1
                )
            })
        }
    }

    private struct Palette {
        let canvas: AdaptiveColor
        let card: AdaptiveColor
        let ink: AdaptiveColor
        let border: AdaptiveColor
        let accents: [AdaptiveColor]
    }

    private static let oceanColors = Palette(
        canvas: .init(0xe2eff7, 0x0c1b2b), card: .init(0xf5fbff, 0x152a40),
        ink: .init(0x15324a, 0xe2f2ff), border: .init(0xb8d2e4, 0x33516d),
        accents: [.init(0x146685, 0x70d6f2), .init(0x215bae, 0x91bfff), .init(0x177068, 0x79dfce),
                  .init(0x5148a8, 0xbabcff), .init(0x2e639a, 0x99cdf2)]
    )

    private static let forestColors = Palette(
        canvas: .init(0xe8f0e4, 0x122219), card: .init(0xf6faf2, 0x1d3024),
        ink: .init(0x233a2a, 0xe9f4e4), border: .init(0xc2d4be, 0x3d5842),
        accents: [.init(0x57651e, 0xd2e292), .init(0x2e6552, 0xa2d7bc), .init(0x236444, 0x8fe5ad),
                  .init(0x25636b, 0x8bd9de), .init(0x785021, 0xefc28d)]
    )

    private static let violetColors = Palette(
        canvas: .init(0xf0e9f7, 0x211829), card: .init(0xfcf7ff, 0x30223c),
        ink: .init(0x402853, 0xf4e8fb), border: .init(0xd9c5e5, 0x5a4269),
        accents: [.init(0x745092, 0xdab1f5), .init(0x484f9d, 0xa9b3f9), .init(0x4c5a87, 0xaecafa),
                  .init(0x77468e, 0xe4aff1), .init(0x874479, 0xf0addb)]
    )

    private static let graphiteColors = Palette(
        canvas: .init(0xe9ebed, 0x191b1d), card: .init(0xf8f9fa, 0x282b2e),
        ink: .init(0x292f36, 0xeff2f5), border: .init(0xccd0d4, 0x474c52),
        accents: [.init(0x4b5661, 0xc6d0dc), .init(0x435d76, 0xafc5d9), .init(0x455d56, 0xb1ccc0),
                  .init(0x59566b, 0xc8c0d7), .init(0x68515a, 0xd4b8c0)]
    )
}

extension EnvironmentValues {
    @Entry var dashboardTheme: DashboardTheme = .original
}
