import Foundation
import CommonCrypto

public final class LuxBackup {
    public enum BackupError: Error {
        case noPassphrase
        case encodingFailed
        case encryptionFailed
        case decryptionFailed
        case decodingFailed
    }

    public static func export() throws -> Data {
        let settings = LuxSettings.current
        guard !settings.backupPassphrase.isEmpty else {
            throw BackupError.noPassphrase
        }
        guard let plaintext = try? JSONEncoder().encode(settings) else {
            throw BackupError.encodingFailed
        }
        return try encrypt(plaintext, passphrase: settings.backupPassphrase)
    }

    public static func restore(from data: Data, passphrase: String) throws {
        let plaintext = try decrypt(data, passphrase: passphrase)
        guard let settings = try? JSONDecoder().decode(LuxSettings.self, from: plaintext) else {
            throw BackupError.decodingFailed
        }
        LuxSettingsStore.shared.update { _ in settings }
    }

    private static func deriveKey(_ passphrase: String, salt: Data) -> Data {
        var derivedKey = Data(count: kCCKeySizeAES256)
        let passphraseData = Data(passphrase.utf8)
        _ = derivedKey.withUnsafeMutableBytes { derivedBytes in
            passphraseData.withUnsafeBytes { passphraseBytes in
                salt.withUnsafeBytes { saltBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passphraseBytes.baseAddress?.assumingMemoryBound(to: Int8.self),
                        passphraseData.count,
                        saltBytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        100_000,
                        derivedBytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
                        kCCKeySizeAES256
                    )
                }
            }
        }
        return derivedKey
    }

    private static func encrypt(_ data: Data, passphrase: String) throws -> Data {
        var salt = Data(count: 16)
        _ = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        var iv = Data(count: kCCBlockSizeAES128)
        _ = iv.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, kCCBlockSizeAES128, $0.baseAddress!) }
        let key = deriveKey(passphrase, salt: salt)

        var outputLength: Int = 0
        let outputSize = data.count + kCCBlockSizeAES128
        var output = Data(count: outputSize)
        let status = output.withUnsafeMutableBytes { outputBytes in
            data.withUnsafeBytes { dataBytes in
                key.withUnsafeBytes { keyBytes in
                    iv.withUnsafeBytes { ivBytes in
                        CCCrypt(
                            CCOperation(kCCEncrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(kCCOptionPKCS7Padding),
                            keyBytes.baseAddress, kCCKeySizeAES256,
                            ivBytes.baseAddress,
                            dataBytes.baseAddress, data.count,
                            outputBytes.baseAddress, outputSize,
                            &outputLength
                        )
                    }
                }
            }
        }
        guard status == kCCSuccess else { throw BackupError.encryptionFailed }
        output.count = outputLength
        return salt + iv + output
    }

    private static func decrypt(_ data: Data, passphrase: String) throws -> Data {
        guard data.count > 16 + kCCBlockSizeAES128 else { throw BackupError.decryptionFailed }
        let salt = data.prefix(16)
        let iv = data[16..<(16 + kCCBlockSizeAES128)]
        let ciphertext = data.dropFirst(16 + kCCBlockSizeAES128)
        let key = deriveKey(passphrase, salt: salt)

        var outputLength: Int = 0
        let decOutputSize = ciphertext.count + kCCBlockSizeAES128
        var output = Data(count: decOutputSize)
        let status = output.withUnsafeMutableBytes { outputBytes in
            ciphertext.withUnsafeBytes { cipherBytes in
                key.withUnsafeBytes { keyBytes in
                    iv.withUnsafeBytes { ivBytes in
                        CCCrypt(
                            CCOperation(kCCDecrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(kCCOptionPKCS7Padding),
                            keyBytes.baseAddress, kCCKeySizeAES256,
                            ivBytes.baseAddress,
                            cipherBytes.baseAddress, ciphertext.count,
                            outputBytes.baseAddress, decOutputSize,
                            &outputLength
                        )
                    }
                }
            }
        }
        guard status == kCCSuccess else { throw BackupError.decryptionFailed }
        output.count = outputLength
        return output
    }
}
