// Maintainer-only command. Never include the executable or the signing key in a release.
import CryptoKit
import Foundation
import Security

typealias SigningKey = Curve25519.Signing.PrivateKey

func stop(_ message:String) -> Never {
    FileHandle.standardError.write(Data((message+"\n").utf8))
    exit(1)
}

let query:[String:Any] = [
    kSecClass as String:kSecClassGenericPassword,
    kSecAttrService as String:"org.animalduo.builder.mac.release.ed25519.v1",
    kSecAttrAccount as String:"AnimalDuo Mac release signer"
]

func loadKey() throws -> SigningKey {
    var options=query
    options[kSecReturnData as String]=true
    options[kSecMatchLimit as String]=kSecMatchLimitOne
    var result:CFTypeRef?
    let status=SecItemCopyMatching(options as CFDictionary,&result)
    guard status==errSecSuccess,let bytes=result as? Data else {stop("Signing key unavailable in login keychain (\(status)).")}
    return try SigningKey(rawRepresentation:bytes)
}

func createKey() -> SigningKey {
    let key=SigningKey()
    var record=query
    record[kSecValueData as String]=key.rawRepresentation
    record[kSecAttrLabel as String]="AnimalDuo Mac update signing key"
    record[kSecAttrAccessible as String]=kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    let status=SecItemAdd(record as CFDictionary,nil)
    guard status==errSecSuccess else {stop("Cannot add a new signing key (\(status)). Existing keys are never replaced.")}
    return key
}

let args=Array(CommandLine.arguments.dropFirst())
guard args.count==2 else {stop("Use init PUBLIC_KEY, public PUBLIC_KEY or sign ARCHIVE.zip")}
let file=URL(fileURLWithPath:args[1])
do {
    switch args[0] {
    case "init","public":
        guard !FileManager.default.fileExists(atPath:file.path) else {stop("Choose a new public key file.")}
        let key=try args[0]=="init" ? createKey():loadKey()
        try Data((key.publicKey.rawRepresentation.base64EncodedString()+"\n").utf8).write(to:file,options:.withoutOverwriting)
        print("Wrote update public key.")
    case "sign":
        guard file.lastPathComponent.range(of:#"^AnimalDuo-Builder-[0-9]+(\.[0-9]+){1,2}-macOS-arm64\.zip$"#,options:.regularExpression) != nil else {
            stop("Expected a versioned AnimalDuo Mac builder ZIP.")
        }
        let key=try loadKey()
        let pin=try String(contentsOfFile:"UpdateKey.pub",encoding:.utf8).trimmingCharacters(in:.whitespacesAndNewlines)
        guard pin==key.publicKey.rawRepresentation.base64EncodedString() else {stop("Signing key differs from the published key.")}
        let archive=try Data(contentsOf:file,options:.mappedIfSafe)
        let sig=try key.signature(for:archive)
        guard key.publicKey.isValidSignature(sig,for:archive) else {stop("Signature verification failed.")}
        try Data((sig.base64EncodedString()+"\n").utf8).write(to:file.appendingPathExtension("sig"),options:.withoutOverwriting)
        print("Verified and saved \(file.lastPathComponent).sig")
    default:stop("Unknown signing operation.")
    }
} catch {stop("Failed to process release file: \(error.localizedDescription)")}

