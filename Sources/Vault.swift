import CryptoKit
import Foundation
import Security

struct Pins: Codable {
    var text: [String] = []
    var files: [String] = []
}

/// AES-GCM for everything Rook writes to disk.
enum Vault {
    private static let store = UserDefaults.standard
    private static var cached: SymmetricKey?
    /// A new key each launch, so leftover temporary files can't be read.
    private static let session = SymmetricKey(size: .bits256)

    /// The key for pins, kept in the login Keychain.
    private static func key() -> SymmetricKey? {
        if let cached { return cached }
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: "io.github.haffels.rook",
                                   kSecAttrAccount as String: "pins"]
        var query = base
        query[kSecReturnData as String] = true
        var found: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &found)
        if status == errSecSuccess, let data = found as? Data {
            cached = SymmetricKey(data: data)
        } else if status == errSecItemNotFound {
            let new = SymmetricKey(size: .bits256)
            var item = base
            item[kSecValueData as String] = new.withUnsafeBytes { Data($0) }
            if SecItemAdd(item as CFDictionary, nil) == errSecSuccess { cached = new }
        }
        return cached
    }

    /// Nil means the Keychain refused, so the saved pins must be left alone.
    static func load() -> Pins? {
        guard let sealed = store.data(forKey: "sealedPins") else {
            // Plain text pins from older versions.
            return Pins(text: store.stringArray(forKey: "pins") ?? [],
                        files: store.stringArray(forKey: "filePins") ?? [])
        }
        guard let key = key() else { return nil }
        guard let box = try? AES.GCM.SealedBox(combined: sealed),
              let plain = try? AES.GCM.open(box, using: key),
              let pins = try? JSONDecoder().decode(Pins.self, from: plain) else { return nil }
        return pins
    }

    static func save(_ pins: Pins) {
        if pins.text.isEmpty && pins.files.isEmpty {
            store.removeObject(forKey: "sealedPins")
        } else {
            guard let key = key(), let plain = try? JSONEncoder().encode(pins),
                  let sealed = try? AES.GCM.seal(plain, using: key).combined else { return }
            store.set(sealed, forKey: "sealedPins")
        }
        store.removeObject(forKey: "pins")
        store.removeObject(forKey: "filePins")
    }

    static func writeTemp(_ data: Data, to url: URL) -> Bool {
        guard let sealed = try? AES.GCM.seal(data, using: session).combined else { return false }
        return (try? sealed.write(to: url)) != nil
    }

    static func openTemp(_ url: URL) -> Data? {
        guard let sealed = try? Data(contentsOf: url),
              let box = try? AES.GCM.SealedBox(combined: sealed) else { return nil }
        return try? AES.GCM.open(box, using: session)
    }
}
