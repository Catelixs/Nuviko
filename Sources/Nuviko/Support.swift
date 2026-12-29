import AppKit
import CoreImage
import SwiftUI

/// The Command Line Tools miss the macro behind `@State`; this name avoids it.
typealias Local<Value> = SwiftUI.State<Value>

enum AppInfo {
    static let name = "Nuviko"
    static var displayName: String { name }
    /// The pages for the makers: only with developer access, and only while Developer Mode is on.
    static var showsDeveloper: Bool { isDeveloper && AppSettings.shared.values.developerMode }
    /// Unlocked with a code of the makers (DevAccess); everyone else has the same app without the developer parts.
    static var isDeveloper: Bool { DevAccess.shared.isUnlocked }
    /// When this Nuviko started; macOS does not always know it.
    static let started = Date()
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0" }
    static let bundleID = "io.github.catelixs.nuviko"
    static let repository = "catelixs/Nuviko"
    static var releasesPage: URL { URL(string: "https://github.com/\(repository)/releases/latest")! }
    /// True when it runs from the disk image, or from the hidden place macOS uses for downloads that were not moved yet.
    static var isRunningFromDownload: Bool { isDownload(Bundle.main.bundlePath) }
    static func isDownload(_ path: String) -> Bool { path.hasPrefix("/Volumes/") || path.contains("/AppTranslocation/") }
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }
    /// Only the unit tests; a demo with NUVIKO_HOME still talks to the apps.
    static var isUnitTest: Bool { ProcessInfo.processInfo.processName.contains("xctest") || NSClassFromString("XCTestCase") != nil }
    static var isTest: Bool { testHome != nil || ProcessInfo.processInfo.processName.contains("xctest") || NSClassFromString("XCTestCase") != nil }

    /// Tests set NUVIKO_HOME, so they never touch the real apps or settings. Only in a debug build: the version people
    /// download never takes its data folder from another program.
    static var testHome: String? {
        #if DEBUG
        return ProcessInfo.processInfo.environment["NUVIKO_HOME"]
        #else
        return nil
        #endif
    }

    static let support: URL = {
        if let test = testHome { return URL(fileURLWithPath: test, isDirectory: true) }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/\(displayName)", isDirectory: true)
    }()
}

extension KeyedDecodingContainer {
    /// A missing or damaged value becomes the usual one, so old and hand-written files keep working.
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        ((try? decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
    }
}

/// One item of a list. When it cannot be read, the others still can.
struct Lenient<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: Decoder) { value = try? Value(from: decoder) }
}

extension NSColor {
    convenience init(hex: String) {
        var digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        if digits.count == 6 { digits += "FF" }
        let value = digits.count == 8 ? UInt32(digits, radix: 16) ?? 0x808080FF : 0x808080FF
        func part(_ shift: UInt32) -> CGFloat { CGFloat((value >> shift) & 0xFF) / 255 }
        self.init(srgbRed: part(24), green: part(16), blue: part(8), alpha: part(0))
    }

    /// "#RRGGBB"
    var hex: String {
        let c = usingColorSpace(.sRGB) ?? .black
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(c.redComponent), byte(c.greenComponent), byte(c.blueComponent))
    }

    var luminance: Double {
        let c = usingColorSpace(.sRGB) ?? .black
        return 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
    }
}

extension Color {
    init(hex: String) { self.init(nsColor: NSColor(hex: hex)) }
}

enum Bitmap {
    static let ci = CIContext()

    static func context(_ width: Int, _ height: Int) -> CGContext? {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.interpolationQuality = .high
        return context
    }

    /// Draws with AppKit, for text, symbols and icons.
    static func draw(_ width: Int, _ height: Int, _ body: (NSRect) -> Void) -> CGImage? {
        guard let context = context(width, height) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.current?.imageInterpolation = .high
        body(NSRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }

    static func png(_ image: CGImage) -> Data? { NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) }
}

/// The colours of the wallpaper, for the look of the window.
struct WallpaperMood {
    let picture: CGImage
    let colour: NSColor?

    static func current(_ completion: @escaping (WallpaperMood?) -> Void) {
        // macOS asks before an app may read these folders. A background is not worth that question.
        guard let screen = NSScreen.main, let url = NSWorkspace.shared.desktopImageURL(for: screen),
              !["Desktop", "Documents", "Downloads"].contains(where: { url.path.hasPrefix(NSHomeDirectory() + "/\($0)/") }) else { return completion(nil) }
        DispatchQueue.global(qos: .userInitiated).async {
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 480]
            let mood = CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, options as CFDictionary) }.flatMap(WallpaperMood.init)
            DispatchQueue.main.async { completion(mood) }
        }
    }

    init?(_ image: CGImage) {
        let width = 96, height = 60
        guard let small = Bitmap.context(width, height) else { return nil }
        small.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let tiny = small.makeImage() else { return nil }
        let input = CIImage(cgImage: tiny)
        let soft = input.clampedToExtent().applyingGaussianBlur(sigma: 5).applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.5]).cropped(to: input.extent)
        picture = Bitmap.ci.createCGImage(soft, from: input.extent) ?? tiny
        // The most colourful pixels decide; a grey picture has no colour.
        var best: (NSColor, CGFloat)?
        for x in stride(from: 0, to: width, by: 4) {
            for y in stride(from: 0, to: height, by: 4) {
                guard let data = small.data?.bindMemory(to: UInt8.self, capacity: width * height * 4) else { continue }
                let i = (y * width + x) * 4
                let c = NSColor(srgbRed: CGFloat(data[i]) / 255, green: CGFloat(data[i + 1]) / 255, blue: CGFloat(data[i + 2]) / 255, alpha: 1)
                let score = c.saturationComponent * c.brightnessComponent
                if score > (best?.1 ?? 0.2) { best = (c, score) }
            }
        }
        colour = best.map { NSColor(hue: $0.0.hueComponent, saturation: min(max($0.0.saturationComponent, 0.55), 0.82), brightness: max($0.0.brightnessComponent, 0.88), alpha: 1) }
    }
}

/// When Nuviko stopped unexpectedly twice in a row, it starts without checking and updating by itself, so whatever
/// caused it cannot happen again right away. Everything else works; the next normal stop ends it.
enum SafeStart {
    private static var flag: URL { AppInfo.support.appendingPathComponent("running") }
    private static let key = "unexpectedStops"
    private(set) static var isOn = false
    private(set) static var stops = 0
    private static var began = false

    static func begin() {
        guard !AppInfo.isTest else { return }
        began = true
        // The mark is still there when the last time did not end normally.
        stops = FileManager.default.fileExists(atPath: flag.path) ? UserDefaults.standard.integer(forKey: key) + 1 : 0
        UserDefaults.standard.set(stops, forKey: key)
        isOn = stops >= 2
        try? FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: flag.path, contents: nil)
        if isOn { Log.shared.add(.critical, .app, "Safe start after \(stops) unexpected stops: no automatic checks or updates") }
        else if stops > 0 { Log.warning(.app, "The last time Nuviko did not stop normally") }
    }

    static func end() {
        guard began else { return }
        try? FileManager.default.removeItem(at: flag)
    }
}
