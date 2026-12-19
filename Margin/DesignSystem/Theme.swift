import SwiftUI
import UIKit

// MARK: - Colour

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

enum Theme {
    static let paper = Color(light: 0xFAF8F4, dark: 0x111111)
    static let surface = Color(light: 0xFFFFFF, dark: 0x1B1B1B)
    static let placeholder = Color(light: 0xEEEBE5, dark: 0x232323)
    static let ink = Color(light: 0x1A1A1A, dark: 0xECEAE6)
    static let inkSecondary = Color(light: 0x5F5B55, dark: 0xA29E98)
    static let inkTertiary = Color(light: 0x9A958E, dark: 0x6F6B66)
    static let hairline = Color(light: 0xE6E2DA, dark: 0x2B2B2B)
    static let accent = Color(light: 0x1F6F5C, dark: 0x63C2A6)
    static let accentSoft = Color(light: 0xE3EFEA, dark: 0x1B2E28)

    static let avatarPalette: [Color] = [
        Color(light: 0x7A8B6F, dark: 0x7A8B6F), Color(light: 0xB07D62, dark: 0xB07D62),
        Color(light: 0x5D7A8C, dark: 0x5D7A8C), Color(light: 0x8C6D8F, dark: 0x8C6D8F),
        Color(light: 0xA68A4E, dark: 0xA68A4E), Color(light: 0x4F7D73, dark: 0x4F7D73),
    ]
}

// MARK: - Typography (scales with Dynamic Type)

enum Typo {
    static let display = Font.system(.largeTitle, design: .serif, weight: .bold)
    static let articleTitle = Font.system(.largeTitle, design: .serif, weight: .bold)
    static let featuredTitle = Font.system(.title, design: .serif, weight: .bold)
    static let cardTitle = Font.system(.title3, design: .serif, weight: .bold)
    static let subtitle = Font.system(.title3, design: .serif)
    static let body = Font.system(.title3, design: .serif)
    static let quote = Font.system(.title2, design: .serif).italic()
    static let eyebrow = Font.system(.caption2, weight: .semibold)
}

// MARK: - Buttons

struct PillButtonStyle: ButtonStyle {
    var filled = true
    var compact = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? .footnote.weight(.semibold) : .subheadline.weight(.semibold))
            .padding(.horizontal, compact ? 14 : 20)
            .padding(.vertical, compact ? 7 : 13)
            .foregroundStyle(filled ? Theme.paper : Theme.ink)
            .background(Capsule().fill(filled ? Theme.ink : Color.clear))
            .overlay(Capsule().strokeBorder(filled ? Color.clear : Theme.ink.opacity(0.7), lineWidth: 1))
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.35)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - Haptics

@MainActor
enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}

// MARK: - Helpers

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

enum ReadingTime {
    static func words(in text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }
    /// ~238 words per minute, the commonly cited adult silent-reading average.
    static func minutes(for text: String) -> Int {
        max(1, Int((Double(words(in: text)) / 238).rounded(.up)))
    }
}

extension Date {
    var editorialShort: String {
        if Calendar.current.isDate(self, equalTo: .now, toGranularity: .year) {
            return formatted(.dateTime.month(.abbreviated).day())
        }
        return formatted(.dateTime.month(.abbreviated).day().year())
    }
    var relativeShort: String { formatted(.relative(presentation: .named)) }
}

extension Int {
    var compact: String { formatted(.number.notation(.compactName)) }
}

enum ImageProcessor {
    /// Downscales and JPEG-compresses picked photos before upload.
    static func jpegData(from data: Data, maxDimension: CGFloat = 1600) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let longest = max(image.size.width, image.size.height)
        let scale = min(1, maxDimension / max(longest, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.82)
    }
}
