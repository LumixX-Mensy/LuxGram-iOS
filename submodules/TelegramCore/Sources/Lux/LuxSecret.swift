import CommonCrypto
import CryptoKit
import Foundation

/// What is made out of a password. The password itself is never written anywhere.
enum LuxSecret {
    static let rounds: Int = 200_000
    static let saltLength: Int = 16

    static func random(_ count: Int) -> Data? {
        var bytes = [UInt8](repeating: 0, count: count)
        guard SecRandomCopyBytes(kSecRandomDefault, count, &bytes) == errSecSuccess else {
            return nil
        }
        return Data(bytes)
    }

    /// PBKDF2 with SHA-256: 32 bytes. Slow on purpose, so that guessing is slow too.
    static func derive(_ password: String, salt: Data, rounds: Int) -> Data? {
        let characters = Array(password.precomposedStringWithCanonicalMapping.utf8).map { CChar(bitPattern: $0) }
        let saltBytes = [UInt8](salt)
        guard !characters.isEmpty, !saltBytes.isEmpty, rounds > 0 else {
            return nil
        }
        var result = [UInt8](repeating: 0, count: 32)
        let status = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), characters, characters.count, saltBytes, saltBytes.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(rounds), &result, result.count)
        guard Int(status) == kCCSuccess else {
            return nil
        }
        return Data(result)
    }

    /// Takes the same time wherever the difference is.
    static func isEqual(_ lhs: Data, _ rhs: Data) -> Bool {
        guard lhs.count == rhs.count else {
            return false
        }
        var difference: UInt8 = 0
        for (left, right) in zip(lhs, rhs) {
            difference |= left ^ right
        }
        return difference == 0
    }

    static func seal(_ data: Data, password: String) -> LuxSealed? {
        guard let salt = LuxSecret.random(LuxSecret.saltLength), let key = LuxSecret.derive(password, salt: salt, rounds: LuxSecret.rounds) else {
            return nil
        }
        guard let box = try? AES.GCM.seal(data, using: SymmetricKey(data: key)), let combined = box.combined else {
            return nil
        }
        return LuxSealed(salt: salt, rounds: LuxSecret.rounds, box: combined)
    }

    /// Nil for a wrong password and for a damaged file.
    static func open(_ sealed: LuxSealed, password: String) -> Data? {
        // A file from somebody else could ask for so many rounds that the app would stand still.
        guard (1_000 ... 5_000_000).contains(sealed.rounds), let key = LuxSecret.derive(password, salt: sealed.salt, rounds: sealed.rounds) else {
            return nil
        }
        guard let box = try? AES.GCM.SealedBox(combined: sealed.box) else {
            return nil
        }
        return try? AES.GCM.open(box, using: SymmetricKey(data: key))
    }
}

struct LuxSealed: Codable {
    var salt: Data
    var rounds: Int
    var box: Data
}
