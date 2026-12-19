// GitHub issue #31 — the encrypted backup container, byte-compatible with the Android `ExportCodec`.
//
// Layout (all first-party: CryptoKit, CommonCrypto, Compression):
//
//   0   4   "ENDO"                     wrong file → rejected in the first four bytes
//   4   1   container version = 1
//   5   4   header length, big-endian
//   9   N   header JSON, readable      {"magic":"ENDOEXPORT","formatVersion":1,"kdf":{…},"ivBase64":…}
//   9+N …   AES-256-GCM(gzip(envelope JSON)), 16-byte tag appended
//
// The key is PBKDF2-HMAC-SHA256 of the passphrase over a fresh 16-byte salt; a fresh 12-byte nonce per
// file. Salt, nonce and iteration count are READ FROM THE FILE when opening it, so an older file keeps
// working when the default iteration count is raised.
//
// Failures come in three kinds, decided in this order: not a backup at all (magic, lengths, header) and
// too new (versions) before any decryption; a failed authentication tag is a wrong passphrase (or a
// damaged file); a decrypted body that cannot be read is too new.
import Foundation
import CryptoKit
import CommonCrypto

enum BackupError: Error, Equatable, Sendable {
    /// Not a backup file: wrong first bytes, cut short, or an unreadable header.
    case notAnExport
    /// The authentication tag did not verify: wrong passphrase, or the file was changed or damaged.
    case wrongPassphrase
    /// Written by a newer version of the app.
    case unsupported
}

enum BackupCodec {

    static let magic = Data("ENDO".utf8)
    static let containerVersion: UInt8 = 1
    static let prefixLength = 9
    static let maxHeaderLength = 65_536
    static let headerMagic = "ENDOEXPORT"
    static let maxFormatVersion = 1
    static let maxSchemaVersion = 1
    static let kdfAlgorithm = "PBKDF2WithHmacSHA256"
    /// What new files are written with (OWASP's figure for PBKDF2-HMAC-SHA256, and Android's default).
    static let defaultIterations = 600_000
    /// A file asking for more than this is refused, so a crafted header cannot stall the app.
    static let maxIterations = 10_000_000

    /// The readable header. The Android writer leaves out fields that have their default value, so
    /// every one of them has the same default here.
    struct Header: Codable, Equatable {
        var magic: String = BackupCodec.headerMagic
        var formatVersion: Int = 1
        var kdf: KDF
        var ivBase64: String

        struct KDF: Codable, Equatable {
            var alg: String = BackupCodec.kdfAlgorithm
            var iterations: Int = BackupCodec.defaultIterations
            var saltBase64: String
            var keyBits: Int = 256

            init(iterations: Int, saltBase64: String) {
                self.iterations = iterations
                self.saltBase64 = saltBase64
            }

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                alg = try c.decodeIfPresent(String.self, forKey: .alg) ?? BackupCodec.kdfAlgorithm
                iterations = try c.decodeIfPresent(Int.self, forKey: .iterations) ?? BackupCodec.defaultIterations
                saltBase64 = try c.decode(String.self, forKey: .saltBase64)
                keyBits = try c.decodeIfPresent(Int.self, forKey: .keyBits) ?? 256
            }
        }

        init(kdf: KDF, ivBase64: String) {
            self.kdf = kdf
            self.ivBase64 = ivBase64
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            magic = try c.decodeIfPresent(String.self, forKey: .magic) ?? BackupCodec.headerMagic
            formatVersion = try c.decodeIfPresent(Int.self, forKey: .formatVersion) ?? 1
            kdf = try c.decode(KDF.self, forKey: .kdf)
            ivBase64 = try c.decode(String.self, forKey: .ivBase64)
        }
    }

    // MARK: - Write

    /// Encrypt `envelope` under `passphrase`. Two calls with the same input give different bytes
    /// (fresh salt and nonce each time). `iterations` is a parameter so tests can run quickly.
    static func encode(_ envelope: BackupEnvelope, passphrase: String, iterations: Int = defaultIterations) throws -> Data {
        let salt = randomBytes(16)
        let nonceBytes = randomBytes(12)
        let body = try gzip(JSONEncoder().encode(envelope))
        guard let key = deriveKey(passphrase: passphrase, salt: salt, iterations: iterations, keyBits: 256) else {
            throw BackupError.unsupported
        }
        let sealed = try AES.GCM.seal(body, using: key, nonce: AES.GCM.Nonce(data: nonceBytes))

        let header = Header(
            kdf: .init(iterations: iterations, saltBase64: base64NoPadding(salt)),
            ivBase64: base64NoPadding(nonceBytes))
        let headerJSON = try JSONEncoder().encode(header)

        var out = Data()
        out.append(magic)
        out.append(containerVersion)
        out.append(contentsOf: withUnsafeBytes(of: UInt32(headerJSON.count).bigEndian) { Array($0) })
        out.append(headerJSON)
        out.append(sealed.ciphertext)
        out.append(sealed.tag)
        return out
    }

    // MARK: - Read

    /// Open a backup. Never throws for a bad file: every failure is one of the three `BackupError`s.
    static func decode(_ input: Data, passphrase: String) -> Result<BackupEnvelope, BackupError> {
        let bytes = Data(input)   // indices from 0, whatever slice came in.

        // 1. First bytes and minimum length — before any parsing or key derivation.
        guard bytes.count >= prefixLength, bytes.prefix(4) == magic else { return .failure(.notAnExport) }

        // 2. A newer byte layout is "too new", not "broken".
        guard bytes[4] <= containerVersion else { return .failure(.unsupported) }

        // 3. The header length comes from the file: check it before using it.
        let headerLength = bytes[5..<9].reduce(0) { ($0 << 8) | Int($1) }
        guard (1...maxHeaderLength).contains(headerLength), prefixLength + headerLength <= bytes.count else {
            return .failure(.notAnExport)
        }

        // 4.–6. Header JSON, its own magic, its version.
        guard let header = try? JSONDecoder().decode(Header.self, from: bytes[prefixLength..<(prefixLength + headerLength)]),
              header.magic == headerMagic else { return .failure(.notAnExport) }
        guard header.formatVersion <= maxFormatVersion else { return .failure(.unsupported) }

        // 7. Key from the file's OWN parameters, then authenticated decryption.
        guard let salt = dataFromBase64(header.kdf.saltBase64), !salt.isEmpty,
              let nonceBytes = dataFromBase64(header.ivBase64),
              let nonce = try? AES.GCM.Nonce(data: nonceBytes) else { return .failure(.notAnExport) }
        guard header.kdf.alg == kdfAlgorithm,
              [128, 192, 256].contains(header.kdf.keyBits),
              (1...maxIterations).contains(header.kdf.iterations),
              let key = deriveKey(passphrase: passphrase, salt: salt,
                                  iterations: header.kdf.iterations, keyBits: header.kdf.keyBits)
        else { return .failure(.unsupported) }

        let sealedBytes = bytes[(prefixLength + headerLength)...]
        guard sealedBytes.count >= 16,
              let box = try? AES.GCM.SealedBox(nonce: nonce,
                                               ciphertext: sealedBytes.dropLast(16),
                                               tag: sealedBytes.suffix(16)),
              let body = try? AES.GCM.open(box, using: key) else { return .failure(.wrongPassphrase) }

        // 8. The tag verified, so a body that cannot be read is a newer format, not a wrong passphrase.
        guard let json = try? gunzip(body),
              let envelope = try? JSONDecoder().decode(BackupEnvelope.self, from: json) else {
            return .failure(.unsupported)
        }

        // 9. A newer schema is refused.
        guard envelope.schemaVersion <= maxSchemaVersion else { return .failure(.unsupported) }
        return .success(envelope)
    }

    // MARK: - Key derivation

    /// PBKDF2-HMAC-SHA256 over the passphrase's UTF-8 bytes (composed form, so the same typed
    /// characters give the same key on every device).
    static func deriveKey(passphrase: String, salt: Data, iterations: Int, keyBits: Int) -> SymmetricKey? {
        let password = Array(passphrase.precomposedStringWithCanonicalMapping.utf8)
        var derived = [UInt8](repeating: 0, count: keyBits / 8)
        let saltBytes = [UInt8](salt)
        let status = password.withUnsafeBufferPointer { passwordPointer in
            passwordPointer.withMemoryRebound(to: CChar.self) { chars in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    chars.baseAddress, password.count,
                    saltBytes, saltBytes.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    UInt32(iterations),
                    &derived, derived.count)
            }
        }
        defer { derived.withUnsafeMutableBytes { $0.initializeMemory(as: UInt8.self, repeating: 0) } }
        guard status == kCCSuccess else { return nil }
        return SymmetricKey(data: derived)
    }

    private static func randomBytes(_ count: Int) -> Data {
        var generator = SystemRandomNumberGenerator()
        return Data((0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
    }

    // MARK: - Base64 (written without padding, read with or without)

    static func base64NoPadding(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "=", with: "")
    }

    static func dataFromBase64(_ text: String) -> Data? {
        let padded = text + String(repeating: "=", count: (4 - text.count % 4) % 4)
        return Data(base64Encoded: padded)
    }

    // MARK: - gzip (RFC 1952) around the system's raw DEFLATE

    static func gzip(_ data: Data) throws -> Data {
        let deflated = try (data as NSData).compressed(using: .zlib) as Data
        var out = Data([0x1f, 0x8b, 0x08, 0x00, 0, 0, 0, 0, 0x00, 0xff])
        out.append(deflated)
        out.append(contentsOf: littleEndian(crc32(data)))
        out.append(contentsOf: littleEndian(UInt32(truncatingIfNeeded: data.count)))
        return out
    }

    static func gunzip(_ input: Data) throws -> Data {
        let bytes = [UInt8](input)
        guard bytes.count >= 18, bytes[0] == 0x1f, bytes[1] == 0x8b, bytes[2] == 0x08 else { throw BackupError.unsupported }
        let flags = bytes[3]
        var offset = 10
        if flags & 0x04 != 0 {   // extra field
            guard offset + 2 <= bytes.count else { throw BackupError.unsupported }
            offset += 2 + Int(bytes[offset]) + Int(bytes[offset + 1]) << 8
        }
        for flag in [UInt8(0x08), 0x10] where flags & flag != 0 {   // file name, comment: zero-terminated
            while offset < bytes.count, bytes[offset] != 0 { offset += 1 }
            offset += 1
        }
        if flags & 0x02 != 0 { offset += 2 }   // header checksum
        guard offset <= bytes.count - 8 else { throw BackupError.unsupported }

        let deflated = Data(bytes[offset..<(bytes.count - 8)])
        let inflated = try (deflated as NSData).decompressed(using: .zlib) as Data
        let trailer = bytes.suffix(8).map { UInt32($0) }
        let storedCRC = trailer[0] | trailer[1] << 8 | trailer[2] << 16 | trailer[3] << 24
        let storedSize = trailer[4] | trailer[5] << 8 | trailer[6] << 16 | trailer[7] << 24
        guard storedCRC == crc32(inflated), storedSize == UInt32(truncatingIfNeeded: inflated.count) else {
            throw BackupError.unsupported
        }
        return inflated
    }

    private static func littleEndian(_ value: UInt32) -> [UInt8] {
        [UInt8(value & 0xff), UInt8(value >> 8 & 0xff), UInt8(value >> 16 & 0xff), UInt8(value >> 24 & 0xff)]
    }

    private static let crcTable: [UInt32] = (0..<256).map { index in
        (0..<8).reduce(UInt32(index)) { value, _ in value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1 }
    }

    /// CRC-32 as gzip uses it (polynomial 0xEDB88320).
    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data { crc = crcTable[Int((crc ^ UInt32(byte)) & 0xff)] ^ (crc >> 8) }
        return crc ^ 0xFFFF_FFFF
    }
}
