import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
#if canImport(AppKit) && !targetEnvironment(macCatalyst)
import AppKit
#endif

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }

    /// Marks what is happening right now: today, the current time, the event in progress.
    static let live = adaptive(light: (0.88, 0.38, 0.22), dark: (1.00, 0.58, 0.42))

    /// Body text of the timeline: softer than pure black, as in a printed page.
    static let ink = adaptive(light: (0.20, 0.20, 0.20), dark: (0.92, 0.92, 0.92))

    /// The page everything sits on.
    static var surface: Color {
        #if os(macOS)
        Color(nsColor: .textBackgroundColor)
        #else
        Color(uiColor: .systemBackground)
        #endif
    }

    private static func adaptive(light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
        #if os(macOS)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let rgb = isDark ? dark : light
            return NSColor(srgbRed: CGFloat(rgb.0), green: CGFloat(rgb.1), blue: CGFloat(rgb.2), alpha: 1)
        })
        #else
        Color(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(rgb.0), green: CGFloat(rgb.1), blue: CGFloat(rgb.2), alpha: 1)
        })
        #endif
    }
}

extension View {
    /// The floating-control surface: Liquid Glass where the system has it, a material elsewhere.
    @ViewBuilder
    func glassSurface<S: Shape>(in shape: S) -> some View {
        // Liquid Glass arrived with the iOS and macOS 26 SDKs (Swift 6.2). Older Xcodes build the fallback only.
        #if compiler(>=6.2)
        if #available(iOS 26.0, macOS 26.0, *) {
            glassEffect(.regular.interactive(), in: shape)
        } else {
            materialSurface(in: shape)
        }
        #else
        materialSurface(in: shape)
        #endif
    }

    private func materialSurface<S: Shape>(in shape: S) -> some View {
        background(.regularMaterial, in: shape)
            .overlay(shape.stroke(.separator, lineWidth: 0.5))
    }
}

/// A key drawn the way macOS menus and keyboards show it, e.g. ⌘ or N.
struct KeyCap: View {
    let label: String

    init(_ label: String) {
        self.label = label
    }

    var body: some View {
        Text(label)
            .font(.system(size: 11.5, weight: .medium, design: .rounded))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 5)
            .frame(minWidth: 21, minHeight: 21)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.primary.opacity(0.06)))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.13), lineWidth: 0.5)
            )
            .fixedSize()
    }
}

/// A row of key caps for one shortcut, e.g. ⇧ ⌘ N.
struct KeyCaps: View {
    let keys: [String]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                KeyCap(key)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(keys.joined(separator: " "))
    }
}
