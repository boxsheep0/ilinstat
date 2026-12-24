// Run at the repository root with the Info.plist for the release being checked.
// swift script/appcast.swift sign [dist]           (Sparkle private key on stdin)
// swift script/appcast.swift verify [dist]         (no private key required)
// swift script/appcast.swift verify-public [dist]  (optional byte comparison with CI's files)
import CryptoKit
import Foundation

let repository = "https://github.com/boxsheep0/ilinstat/releases"
let latestFeed = "\(repository)/latest/download/appcast.xml"
let signer = ".build/artifacts/sparkle/Sparkle/bin/sign_update"

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}

func run(_ executable: String, _ arguments: [String], input: Data? = nil) throws -> Data {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    let stdin = Pipe(), stdout = Pipe()
    process.standardInput = stdin
    process.standardOutput = stdout
    // sign_update can echo malformed key material on failure. Never forward its output.
    if input != nil { process.standardError = FileHandle.nullDevice }
    try process.run()
    if let input { try stdin.fileHandleForWriting.write(contentsOf: input) }
    try stdin.fileHandleForWriting.close()
    let result = stdout.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw Failure("\(executable) failed") }
    return result
}

struct Release: Decodable, Equatable {
    let CFBundleIdentifier, CFBundleShortVersionString, CFBundleVersion, LSMinimumSystemVersion: String
    let SUFeedURL, SUPublicEDKey: String
    let SURequireSignedFeed, SURequireFeedBundleIdentifier, SUVerifyUpdateBeforeExtraction: Bool
    let SUSignedFeedFailureExpirationInterval: TimeInterval
    let SUAllowsPackageUpdates, SUAllowsKeyRotationBeforeExtraction: Bool

    var zip: String { "ilinstat-\(CFBundleShortVersionString)-macOS-universal.zip" }
    var download: String { "\(repository)/download/v\(CFBundleShortVersionString)" }

    func publicKey() throws -> Curve25519.Signing.PublicKey {
        guard CFBundleIdentifier == "io.github.boxsheep0.ilinstat",
              CFBundleShortVersionString.range(of: #"^\d+\.\d+\.\d+$"#, options: .regularExpression) != nil,
              Int(CFBundleVersion).map({ $0 > 0 && String($0) == CFBundleVersion }) == true,
              LSMinimumSystemVersion.range(of: #"^\d+\.\d+(\.\d+)?$"#, options: .regularExpression) != nil,
              SUFeedURL == latestFeed, SURequireSignedFeed, SURequireFeedBundleIdentifier,
              SUVerifyUpdateBeforeExtraction, SUSignedFeedFailureExpirationInterval == 0,
              !SUAllowsPackageUpdates, !SUAllowsKeyRotationBeforeExtraction,
              let key = Data(base64Encoded: SUPublicEDKey) else {
            throw Failure("Invalid release metadata, Sparkle public key or update policy in Info.plist")
        }
        return try Curve25519.Signing.PublicKey(rawRepresentation: key)
    }

    func feed(signature: String, size: Int) -> Data {
        Data("""
        <?xml version="1.0" encoding="utf-8"?>
        <rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
          <channel>
            <title>ilinstat</title>
            <sparkle:bundleIdentifier>\(CFBundleIdentifier)</sparkle:bundleIdentifier>
            <item>
              <title>ilinstat \(CFBundleShortVersionString)</title>
              <sparkle:version>\(CFBundleVersion)</sparkle:version>
              <sparkle:shortVersionString>\(CFBundleShortVersionString)</sparkle:shortVersionString>
              <sparkle:minimumSystemVersion>\(LSMinimumSystemVersion)</sparkle:minimumSystemVersion>
              <enclosure url="\(download)/\(zip)" length="\(size)" type="application/octet-stream" sparkle:edSignature="\(signature)"/>
            </item>
          </channel>
        </rss>

        """.utf8)
    }

    func sign(_ directory: URL, stage: URL) throws {
        let archive = directory.appendingPathComponent(zip)
        let key = FileHandle.standardInput.readDataToEndOfFile()
        guard let text = String(data: key, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              let bytes = Data(base64Encoded: text), [32, 96].contains(bytes.count) else {
            throw Failure("Missing or malformed Sparkle private key on stdin")
        }
        let input = Data((text + "\n").utf8)
        let flags = ["--ed-key-file", "-", "-p", "--disable-signing-warning"]
        let output = try run(signer, flags + [archive.path], input: input)
        let signature = String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard Data(base64Encoded: signature)?.count == 64 else { throw Failure("Invalid sign_update output") }
        let xml = stage.appendingPathComponent("appcast.xml")
        try feed(signature: signature, size: Data(contentsOf: archive).count).write(to: xml)
        _ = try run(signer, flags + [xml.path], input: input)
        let signed = try Data(contentsOf: xml)
        try verify(directory, signed: signed)
        try signed.write(to: directory.appendingPathComponent("appcast.xml"), options: .atomic)
    }

    func verify(_ directory: URL, signed: Data) throws {
        // Authenticate both files against the checkout before reading anything inside the ZIP.
        let trusted = try publicKey()
        guard let xml = String(data: signed, encoding: .utf8),
              let footer = xml.range(of: "<!-- sparkle-signatures:\nedSignature: "),
              let newline = xml[footer.upperBound...].firstIndex(of: "\n"),
              let signature = Data(base64Encoded: String(xml[footer.upperBound..<newline])) else {
            throw Failure("Missing or malformed Sparkle feed signature")
        }
        let body = Data(xml[..<footer.lowerBound].utf8)
        guard xml[newline...] == "\nlength: \(body.count)\n-->\n",
              trusted.isValidSignature(signature, for: body) else {
            throw Failure("Invalid appcast signature or length. Check the Sparkle signing key")
        }
        let path = directory.appendingPathComponent(zip)
        let archive = try Data(contentsOf: path)
        let checksum = SHA256.hash(data: archive).map { String(format: "%02x", $0) }.joined()
        guard try Data(contentsOf: path.appendingPathExtension("sha256")) == Data("\(checksum)  \(zip)\n".utf8) else {
            throw Failure("SHA256 mismatch for \(zip)")
        }
        guard let prefix = xml.range(of: "sparkle:edSignature=\""),
              let end = xml[prefix.upperBound...].firstIndex(of: "\""),
              let zipSignature = Data(base64Encoded: String(xml[prefix.upperBound..<end])),
              trusted.isValidSignature(zipSignature, for: archive) else {
            throw Failure("Invalid Sparkle ZIP signature")
        }
        let plist = try run("/usr/bin/unzip", ["-p", path.path, "ilinstat.app/Contents/Info.plist"])
        let app = try PropertyListDecoder().decode(Release.self, from: plist)
        guard self == app, try app.publicKey().rawRepresentation == trusted.rawRepresentation else {
            throw Failure("The archived app's public key or metadata differs from Info.plist")
        }
        // Enforce the complete expected document, including a tag-pinned URL and exact byte length.
        guard body == app.feed(signature: zipSignature.base64EncodedString(), size: archive.count) else {
            throw Failure("Signed appcast does not match the archived app")
        }
    }

    func fetch(into directory: URL, comparingWith local: URL?) throws {
        for file in ["appcast.xml", zip, zip + ".sha256"] {
            let url = file == "appcast.xml" ? latestFeed : "\(download)/\(file)"
            let path = directory.appendingPathComponent(file)
            for attempt in 1...6 {
                _ = try run("/usr/bin/curl", ["-q", "-fsSL", "--proto", "=https", "--retry", "3",
                    "--retry-all-errors", "--max-time", "60", "-o", path.path, url])
                guard let local else { break }
                if FileManager.default.contentsEqual(atPath: path.path,
                                                     andPath: local.appendingPathComponent(file).path) { break }
                // GitHub's latest redirect can briefly serve a cached previous release.
                guard attempt < 6 else { throw Failure("Published \(file) differs from the local release") }
                sleep(5)
            }
        }
    }
}

func main() throws {
    let args = CommandLine.arguments
    guard (2...3).contains(args.count), ["sign", "verify", "verify-public"].contains(args[1]) else {
        throw Failure("Usage: swift script/appcast.swift sign|verify|verify-public [directory]")
    }
    let release = try PropertyListDecoder().decode(Release.self, from: Data(contentsOf: URL(fileURLWithPath: "Info.plist")))
    _ = try release.publicKey()
    let stage = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: stage, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: stage) }
    let local = args.count == 3 ? URL(fileURLWithPath: args[2]) : nil
    var directory = local ?? URL(fileURLWithPath: "dist")
    if args[1] == "sign" {
        try release.sign(directory, stage: stage)
    } else {
        if args[1] == "verify-public" {
            try release.fetch(into: stage, comparingWith: local)
            directory = stage
        }
        try release.verify(directory, signed: Data(contentsOf: directory.appendingPathComponent("appcast.xml")))
    }
    print("Verified appcast.xml, \(release.zip) and SHA256 for build \(release.CFBundleVersion)")
}

do {
    try main()
} catch {
    fputs("Release verification failed: \(error)\n", stderr)
    exit(1)
}
