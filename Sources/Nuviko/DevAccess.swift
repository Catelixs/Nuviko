import AppKit
import CryptoKit
import IOKit

/// Who may use Developer Mode in Nuviko. The maker has a secret key; the app only knows the public half, so the
/// source being open gives nobody a way in.
///
/// 1. Someone opens Settings > Developer access and sees a request code, made for that one Mac.
/// 2. The maker's Nuviko signs it, which gives an unlock code.
/// 3. That code only works on that Mac. The maker's own Mac is unlocked because it holds the key.
///
/// The source is open, so someone could still build a Nuviko without this lock; it keeps Developer Mode of the app everyone has
/// for the people you chose.
final class DevAccess: ObservableObject {
    static let shared = DevAccess()

    @Published private(set) var isUnlocked = false
    /// This Mac holds the secret key.
    @Published private(set) var isOwner = false

    /// The public half, put in the app by `Scripts/build-app.sh --dev` from Resources/DevKey.pub.
    static var publicKey: Curve25519.Signing.PublicKey? {
        guard let url = Bundle.main.url(forResource: "DevKey", withExtension: "pub"),
              let text = try? String(contentsOf: url, encoding: .utf8),
              let data = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        return try? Curve25519.Signing.PublicKey(rawRepresentation: data)
    }

    /// The secret key of the maker, outside every app folder so removing Nuviko does not take it along. Like an SSH key:
    /// only readable for your own account.
    static var keyFile: URL {
        #if DEBUG
        // For trying the locked state: NUVIKO_KEY=/tmp/none
        if let path = ProcessInfo.processInfo.environment["NUVIKO_KEY"] { return URL(fileURLWithPath: path) }
        #endif
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Catelixs/Nuviko dev key")
    }

    static var secretKey: Curve25519.Signing.PrivateKey? {
        guard let text = try? String(contentsOf: keyFile, encoding: .utf8), let data = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        return try? Curve25519.Signing.PrivateKey(rawRepresentation: data)
    }

    private struct Saved: Codable { var nonce: String; var code: String? }
    private var saved: Saved
    private var file: URL { AppInfo.support.appendingPathComponent("access.json") }

    private init() {
        if let read = try? JSONDecoder().decode(Saved.self, from: Data(contentsOf: AppInfo.support.appendingPathComponent("access.json"))), Data(hex: read.nonce)?.count == 4 {
            saved = read
        } else {
            saved = Saved(nonce: Self.randomHex(4), code: nil)
        }
        refresh()
    }

    /// Looks again: after a restore, or a new key.
    func refresh() {
        guard let key = Self.publicKey else { isUnlocked = false; isOwner = false; return }
        isOwner = Self.secretKey.map { $0.publicKey.rawRepresentation == key.rawRepresentation } ?? false
        isUnlocked = isOwner || saved.code.map { Self.verify(request: requestCode, code: $0, key: key, machine: Self.machine) } ?? false
    }

    /// What this Mac asks for; stays the same until it is unlocked.
    var requestCode: String { Self.request(machine: Self.machine, nonce: saved.nonce) }

    /// Called when the request code is shown: it must stay the same while someone waits for the answer. Only then a
    /// file is written, so people who never look have nothing extra on their Mac.
    func keepRequest() {
        guard !AppInfo.isTest, !FileManager.default.fileExists(atPath: file.path) else { return }
        save()
    }

    func unlock(_ code: String) -> Bool {
        guard let key = Self.publicKey, Self.verify(request: requestCode, code: code, key: key, machine: Self.machine) else {
            Log.warning(.app, "An unlock code was refused")
            return false
        }
        saved.code = code.trimmingCharacters(in: .whitespacesAndNewlines)
        save()
        refresh()
        Log.info(.app, "Developer Mode unlocked on this Mac")
        return true
    }

    func lock() {
        saved = Saved(nonce: Self.randomHex(4), code: nil)
        save()
        refresh()
        Log.info(.app, "Developer Mode locked on this Mac")
    }

    /// For the maker: the unlock code for someone else's request code.
    func grant(_ request: String) -> String? {
        guard isOwner, let key = Self.secretKey, Self.parse(request) != nil else { return nil }
        Log.info(.app, "Unlock code made for a request")
        return Self.sign(request: request, key: key)
    }

    private func save() {
        try? FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        try? JSONEncoder().encode(saved).write(to: file, options: .atomic)
    }

    // MARK: - The codes, without anything of this Mac, so the tests can use them

    /// "NVK-XXXX-XXXX-XXXX-XXXX-XXXX": 8 bytes for the Mac, 4 random.
    static func request(machine: Data, nonce: String) -> String {
        let raw = machine.prefix(8) + (Data(hex: nonce) ?? Data())
        let letters = Base32.encode(raw)
        return "NVK-" + stride(from: 0, to: letters.count, by: 4).map { start in
            String(letters[letters.index(letters.startIndex, offsetBy: start)..<letters.index(letters.startIndex, offsetBy: min(start + 4, letters.count))])
        }.joined(separator: "-")
    }

    /// The bytes in a request code, or nil when it is not one.
    static func parse(_ request: String) -> Data? {
        let clean = request.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.hasPrefix("NVK-") else { return nil }
        let data = Base32.decode(String(clean.dropFirst(4)).replacingOccurrences(of: "-", with: ""))
        return data?.count == 12 ? data : nil
    }

    private static func message(_ request: String) -> Data {
        Data(("nuviko-dev-unlock-v1:" + request.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)).utf8)
    }

    static func sign(request: String, key: Curve25519.Signing.PrivateKey) -> String? {
        (try? key.signature(for: message(request)))?.base64EncodedString()
    }

    /// The code fits the request, and the request was made on this Mac.
    static func verify(request: String, code: String, key: Curve25519.Signing.PublicKey, machine: Data) -> Bool {
        guard let raw = parse(request), raw.prefix(8) == machine.prefix(8),
              let signature = Data(base64Encoded: code.trimmingCharacters(in: .whitespacesAndNewlines)) else { return false }
        return key.isValidSignature(signature, for: message(request))
    }

    /// Who this Mac is, without telling: a hash of its hardware number, never the number itself.
    static let machine: Data = {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        defer { IOObjectRelease(service) }
        let uuid = IORegistryEntryCreateCFProperty(service, "IOPlatformUUID" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String ?? NSUserName()
        return Data(SHA256.hash(data: Data(("nuviko:" + uuid).utf8)))
    }()

    static func randomHex(_ bytes: Int) -> String {
        (0..<bytes).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
    }
}

/// Letters and digits that cannot be mixed up when someone types them over.
enum Base32 {
    private static let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    static func encode(_ data: Data) -> String {
        var out = "", buffer = 0, bits = 0
        for byte in data {
            buffer = (buffer << 8) | Int(byte)
            bits += 8
            while bits >= 5 {
                out.append(alphabet[(buffer >> (bits - 5)) & 31])
                bits -= 5
            }
        }
        if bits > 0 { out.append(alphabet[(buffer << (5 - bits)) & 31]) }
        return out
    }

    static func decode(_ text: String) -> Data? {
        var out = Data(), buffer = 0, bits = 0
        for char in text {
            guard let value = alphabet.firstIndex(of: char) else { return nil }
            buffer = (buffer << 5) | value
            bits += 5
            if bits >= 8 {
                out.append(UInt8((buffer >> (bits - 8)) & 255))
                bits -= 8
            }
        }
        return out
    }
}

extension Data {
    init?(hex: String) {
        guard hex.count % 2 == 0 else { return nil }
        var data = Data()
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            guard let byte = UInt8(hex[index..<next], radix: 16) else { return nil }
            data.append(byte)
            index = next
        }
        self = data
    }
}
