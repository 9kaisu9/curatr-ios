import SwiftUI
import UIKit

/// The colours iOS draws the status bar's clock and battery in.
///
/// It reads against the screen's ground (`ground`, black on light and white on dark) unless a screen
/// says otherwise. A screen whose own picture runs up behind the status bar — a List's photo or
/// card-colour band — picks whichever of black or white reads best over it (`over(luminance:)`), with
/// `.curatrStatusBar(_:)`.
enum StatusBarColor: Equatable {
    case ground
    case black
    case white

    /// Whichever of black or white has the higher contrast (WCAG's ratio) over a background of the
    /// given relative luminance, 0 for black to 1 for white.
    static func over(luminance: Double) -> StatusBarColor {
        let againstWhite = 1.05 / (luminance + 0.05)
        let againstBlack = (luminance + 0.05) / 0.05
        return againstWhite > againstBlack ? .white : .black
    }

    /// WCAG's contrast ratio between two relative luminances, from 1 to 21.
    static func contrast(_ first: Double, _ second: Double) -> Double {
        (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    /// Relative luminance (WCAG) of a colour.
    static func luminance(of color: Color) -> Double {
        var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return luminance(red: Double(red), green: Double(green), blue: Double(blue))
    }

    /// Relative luminance (WCAG) of a colour given as 0–1 sRGB components.
    static func luminance(red: Double, green: Double, blue: Double) -> Double {
        func linear(_ component: Double) -> Double {
            component <= 0.03928 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// The average relative luminance of the strip `stripHeight` tall along the top of `image`, as
    /// it shows cropped to fill `frame` — centred, as `scaledToFill()` crops it. That strip is what
    /// sits behind the status bar when the image runs up to the top of the screen. nil for an empty
    /// frame or image.
    static func luminance(ofTop stripHeight: CGFloat, of image: UIImage, filling frame: CGSize) -> Double? {
        guard frame.width > 0, frame.height > 0, image.size.width > 0, image.size.height > 0 else { return nil }
        // Drawn small: an average needs only a few pixels.
        let scale = 32 / frame.width
        let width = 32
        let height = max(1, Int((min(stripHeight, frame.height) * scale).rounded(.up)))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            // UIKit draws top-down and respects the image's orientation.
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(context)
            let fill = max(frame.width / image.size.width, frame.height / image.size.height) * scale
            let size = CGSize(width: image.size.width * fill, height: image.size.height * fill)
            let origin = CGPoint(x: (frame.width * scale - size.width) / 2, y: (frame.height * scale - size.height) / 2)
            image.draw(in: CGRect(origin: origin, size: size))
            UIGraphicsPopContext()
            return true
        }
        guard drawn else { return nil }
        var total = 0.0
        for pixel in stride(from: 0, to: pixels.count, by: 4) {
            total += luminance(
                red: Double(pixels[pixel]) / 255,
                green: Double(pixels[pixel + 1]) / 255,
                blue: Double(pixels[pixel + 2]) / 255
            )
        }
        return total / Double(width * height)
    }
}

extension ListColor {
    /// Its relative luminance (WCAG), 0 for black to 1 for white.
    var luminance: Double {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
        return StatusBarColor.luminance(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

extension View {
    /// Draws the status bar's clock and battery in `color` while this screen is shown, back to
    /// whatever the screen beneath it asked for, or the ground's, once it goes.
    ///
    /// SwiftUI only sets the status bar through the system navigation bar, which Curatr hides
    /// (ADR-0012), so this goes through `StatusBarHost` instead.
    func curatrStatusBar(_ color: StatusBarColor) -> some View {
        modifier(StatusBarClaim(color: color))
    }
}

/// One screen's say over the status bar's colour, from when it appears until it goes. The latest
/// to appear wins: a pushed screen can appear before the one it covers has gone, and that one
/// going mustn't take the colour from it.
private struct StatusBarClaim: ViewModifier {
    let color: StatusBarColor
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { StatusBarHost.claim(id, color) }
            .onChange(of: color) { StatusBarHost.claim(id, color) }
            .onDisappear { StatusBarHost.release(id) }
    }
}

/// The view controller at the root of the app's window that answers for the status bar's colour.
///
/// UIKit asks the window's root view controller, and SwiftUI's own root answers only from the
/// system navigation bar. So `install()` puts this in its place, holding SwiftUI's root as its only
/// child: the status bar's colour comes from here, while whether it's hidden (the photo viewer)
/// is still SwiftUI's to say. Installed once, as the app's first screen appears — swapping the
/// root later, under a screen, would make SwiftUI see that screen disappear and appear again.
final class StatusBarHost: UIViewController {
    private var color: StatusBarColor = .ground {
        didSet { setNeedsStatusBarAppearanceUpdate() }
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        switch color {
        // UIKit picks this one from the appearance, and follows it as it changes.
        case .ground: .default
        case .black: .darkContent
        case .white: .lightContent
        }
    }

    override var childForStatusBarStyle: UIViewController? { nil }
    override var childForStatusBarHidden: UIViewController? { children.first }

    @MainActor
    static func install() {
        guard let window = keyWindow, let root = window.rootViewController, !(root is StatusBarHost) else { return }
        let host = StatusBarHost()
        window.rootViewController = host
        host.addChild(root)
        root.view.frame = host.view.bounds
        root.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.addSubview(root.view)
        root.didMove(toParent: host)
    }

    /// Every screen's claim on the colour, the latest to appear last.
    @MainActor private static var claims: [(id: UUID, color: StatusBarColor)] = []

    /// Sets a screen's colour: as it appears, it goes on top; changed later, it keeps its place.
    @MainActor
    static func claim(_ id: UUID, _ color: StatusBarColor) {
        if let index = claims.firstIndex(where: { $0.id == id }) {
            claims[index].color = color
        } else {
            claims.append((id, color))
        }
        show()
    }

    @MainActor
    static func release(_ id: UUID) {
        claims.removeAll { $0.id == id }
        show()
    }

    @MainActor
    private static func show() {
        (keyWindow?.rootViewController as? StatusBarHost)?.color = claims.last?.color ?? .ground
    }

    @MainActor
    private static var keyWindow: UIWindow? {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        return windows.first(where: \.isKeyWindow) ?? windows.first
    }
}
