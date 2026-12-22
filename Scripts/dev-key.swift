// Makes the developer key of Nuviko Dev. Run it once, on your own Mac:
//   swift Scripts/dev-key.swift          makes a key, unless there already is one
//   swift Scripts/dev-key.swift --force  makes a new one; unlock codes you gave before stop working
//
// The secret half goes to ~/Library/Application Support/Catelixs/Nuviko dev key (only readable for you), never in this
// folder. The public half goes to Resources/DevKey.pub; that one is safe to share and goes in Nuviko.
// Keep the secret half safe: a recovery file of Nuviko (Settings > Developer) has it too.
import CryptoKit
import Foundation

let files = FileManager.default
let keyFile = files.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Catelixs/Nuviko dev key")
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let publicFile = root.appendingPathComponent("Resources/DevKey.pub")
let force = CommandLine.arguments.contains("--force")

func publicHalf(of text: String) -> String? {
    guard let data = Data(base64Encoded: text.trimmingCharacters(in: .whitespacesAndNewlines)),
          let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: data) else { return nil }
    return key.publicKey.rawRepresentation.base64EncodedString()
}

if !force, let text = try? String(contentsOf: keyFile, encoding: .utf8) {
    guard let pub = publicHalf(of: text) else {
        print("There is a key file, but it cannot be read. Look at it, or make a new one with --force.")
        exit(1)
    }
    // Put the public half back, for when Resources/DevKey.pub went missing.
    try "\(pub)\n".write(to: publicFile, atomically: true, encoding: .utf8)
    print("You already have a developer key. Resources/DevKey.pub fits it.")
    exit(0)
}

if force, files.fileExists(atPath: keyFile.path) {
    let old = keyFile.deletingLastPathComponent().appendingPathComponent("Nuviko dev key (old \(Int(Date().timeIntervalSince1970)))")
    try files.moveItem(at: keyFile, to: old)
    print("The old key is kept as \(old.lastPathComponent).")
}

let key = Curve25519.Signing.PrivateKey()
try files.createDirectory(at: keyFile.deletingLastPathComponent(), withIntermediateDirectories: true)
try Data(key.rawRepresentation.base64EncodedString().utf8).write(to: keyFile, options: .atomic)
try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: keyFile.path)
try files.createDirectory(at: publicFile.deletingLastPathComponent(), withIntermediateDirectories: true)
try "\(key.publicKey.rawRepresentation.base64EncodedString())\n".write(to: publicFile, atomically: true, encoding: .utf8)
print("Made a developer key. Build Nuviko again: Scripts/build-app.sh")
