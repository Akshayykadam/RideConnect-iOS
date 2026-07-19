import Foundation
import CommonCrypto
import Security
import os.log

/// KTM TFT BLE Authentication — Ported from Android's AesChallengeAuth.
/// Fully matches the reverse-engineered pairing and session challenge protocol.
final class AESChallengeAuth: AuthProvider, ObservableObject {
    static let shared = AESChallengeAuth()
    
    private let logger = Logger(subsystem: "com.ktmnav.ios", category: "AESChallengeAuth")
    
    private static let prefsKeyCount = "ktm_auth_key_count"
    private static let prefsKeyPrefix = "ktm_auth_key_"
    
    // Auth state
    private var initialMessage: Data?
    private var phoneRandom: Data?
    private var derivedIv: Data?
    private var derivedSecret: Data?
    private var selectedKey: Data?
    private var storedKeys: [Data] = []
    
    @Published private var _isAuthenticated = false
    var isAuthenticated: Bool { _isAuthenticated }
    
    private init() {
        loadKeys()
    }
    
    private func loadKeys() {
        storedKeys.removeAll()
        let count = UserDefaults.standard.integer(forKey: Self.prefsKeyCount)
        for i in 0..<count {
            if let base64Str = UserDefaults.standard.string(forKey: "\(Self.prefsKeyPrefix)\(i)"),
               let data = Data(base64Encoded: base64Str) {
                storedKeys.append(data)
            }
        }
        if count > 0 {
            logger.info("Loaded \(self.storedKeys.count) persisted keys from UserDefaults")
        }
    }
    
    private func saveKeys() {
        UserDefaults.standard.set(storedKeys.count, forKey: Self.prefsKeyCount)
        for (i, key) in storedKeys.enumerated() {
            UserDefaults.standard.set(key.base64EncodedString(), forKey: "\(Self.prefsKeyPrefix)\(i)")
        }
        logger.info("Persisted \(self.storedKeys.count) keys to UserDefaults")
    }
    
    func processChallenge(_ challenge: Data) async throws -> Data {
        logger.info("━━━ AUTH CHALLENGE ━━━")
        logger.debug("Challenge size: \(challenge.count) bytes, hex: \(challenge.map { String(format: "%02x", $0) }.joined(separator: " "))")
        
        if initialMessage == nil {
            logger.info("→ ROUND 1: Key Exchange (first message)")
            return handleRound1(bikeMsg: challenge)
        } else if challenge == initialMessage {
            logger.info("→ ROUND 1 REPEAT: Bike re-sent initial message. Resetting state.")
            resetState()
            return handleRound1(bikeMsg: challenge)
        } else {
            logger.info("→ ROUND 2+: Encrypted command from bike")
            return try handleRound2Plus(encrypted: challenge)
        }
    }
    
    /// Round 1: Key Exchange
    /// - Generate 16 random bytes
    /// - Derive IV and Secret by interleaving bike + phone bytes
    /// - Return the raw random bytes (NO encryption)
    private func handleRound1(bikeMsg: Data) -> Data {
        var random = Data(count: 16)
        _ = random.withUnsafeMutableBytes {
            SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!)
        }
        
        logger.debug("Phone random: \(random.map { String(format: "%02x", $0) }.joined(separator: " "))")
        
        initialMessage = bikeMsg
        phoneRandom = random
        
        // Derive IV and Secret by interleaving
        //   IV[0..7]     = bikeMsg[8..15]
        //   IV[8..15]    = random[0..7]
        //   Secret[0..7] = random[8..15]
        //   Secret[8..15]= bikeMsg[0..7]
        var iv = Data(count: 16)
        var secret = Data(count: 16)
        
        for i in 0..<8 {
            iv[i] = bikeMsg[i + 8]
            iv[i + 8] = random[i]
            secret[i] = random[i + 8]
            secret[i + 8] = bikeMsg[i]
        }
        
        derivedIv = iv
        derivedSecret = secret
        
        logger.debug("Derived IV:     \(iv.map { String(format: "%02x", $0) }.joined(separator: " "))")
        logger.debug("Derived Secret: \(secret.map { String(format: "%02x", $0) }.joined(separator: " "))")
        logger.info("Sending raw random bytes as Round 1 response (NO encryption)")
        
        return random
    }
    
    /// Round 2+: Encrypted Command from Bike
    private func handleRound2Plus(encrypted: Data) throws -> Data {
        guard let secret = derivedSecret, let iv = derivedIv else {
            throw NSError(domain: "AESChallengeAuth", code: 1, userInfo: [NSLocalizedDescriptionKey: "No derived secret or IV"])
        }
        
        let decrypted = try decrypt(encrypted, key: secret, iv: iv)
        logger.debug("Decrypted bike message: \(decrypted.map { String(format: "%02x", $0) }.joined(separator: " "))")
        
        guard decrypted.count >= 8 else {
            throw NSError(domain: "AESChallengeAuth", code: 2, userInfo: [NSLocalizedDescriptionKey: "Decrypted payload too short"])
        }
        
        let commandByte = Int(decrypted[2]) & 0xFF
        let paramByte = Int(decrypted[4]) & 0xFF
        let subParamByte = Int(decrypted[6]) & 0xFF
        logger.info("Command byte[2]=0x\(String(format: "%02x", commandByte)), param byte[4]=0x\(String(format: "%02x", paramByte)), sub byte[6]=0x\(String(format: "%02x", subParamByte))")
        
        switch commandByte {
        case 0x00:
            // Bike says "no keys stored" — respond with pairing request
            let hasKeys = !storedKeys.isEmpty
            logger.info("Bike: NO KEYS. Phone hasKeys=\(hasKeys). Sending pairing request.")
            let response = buildControlMessage(param: hasKeys ? 1 : 0)
            return try encrypt(response, key: secret, iv: iv)
            
        case 0x01:
            // Bike says "compute key array"
            logger.info("Bike: COMPUTE KEY ARRAY. Generating keys...")
            return try handleKeyGeneration(decrypted: decrypted, secret: secret, iv: iv)
            
        case 0x10...0x1F:
            // Bike says "use key at index X"
            let keyIndex = commandByte & 0x0F
            logger.info("Bike: USE KEY INDEX \(keyIndex)")
            if !storedKeys.isEmpty && keyIndex < storedKeys.count {
                selectedKey = storedKeys[keyIndex]
                logger.info("Selected key[\(keyIndex)]: \(self.selectedKey!.map { String(format: "%02x", $0) }.joined(separator: " "))")
                DispatchQueue.main.async {
                    self._isAuthenticated = true
                }
                logger.info("✅ AUTHENTICATED!")
                let response = buildControlMessage(param: UInt8(keyIndex | 0x10))
                return try encrypt(response, key: secret, iv: iv)
            } else {
                logger.warning("No stored key at index \(keyIndex). Forcing re-pairing.")
                let response = buildControlMessage(param: 0)
                return try encrypt(response, key: secret, iv: iv)
            }
            
        default:
            logger.warning("Unknown command byte: 0x\(String(format: "%02x", commandByte))")
            let response = buildControlMessage(param: 4)
            return try encrypt(response, key: secret, iv: iv)
        }
    }
    
    func encryptPayload(_ payload: Data) -> Data {
        guard let key = selectedKey, let iv = derivedIv else {
            logger.error("Not authenticated, no selected key or IV")
            return Data()
        }
        
        let padLength = 16 - (payload.count % 16)
        let totalLength = payload.count + 16 + padLength
        var padded = Data(count: totalLength)
        
        // 1. First 16 bytes: Random data
        var startRandom = Data(count: 16)
        _ = startRandom.withUnsafeMutableBytes {
            SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!)
        }
        padded.replaceSubrange(0..<16, with: startRandom)
        
        // 2. Middle bytes: The actual payload
        padded.replaceSubrange(16..<(16 + payload.count), with: payload)
        
        // 3. Trailing bytes: Random padding data
        var padRandom = Data(count: padLength)
        _ = padRandom.withUnsafeMutableBytes {
            SecRandomCopyBytes(kSecRandomDefault, padLength, $0.baseAddress!)
        }
        padded.replaceSubrange((16 + payload.count)..<(totalLength - 1), with: padRandom.prefix(padLength - 1))
        
        // 4. Very last byte: Contains the padding length
        padded[totalLength - 1] = UInt8(padLength)
        
        do {
            return try encrypt(padded, key: key, iv: iv)
        } catch {
            logger.error("Failed to encrypt payload: \(error.localizedDescription)")
            return Data()
        }
    }
    
    func encryptPrpcPayload(_ payload: Data) -> Data {
        // iOS version must also support v1 (standard encrypted payload with 16 byte random prefix)
        // and v2 (no prefix for 20-byte MTU limits).
        // For simplicity, check the characteristic version.
        let isV2 = KTMCharacteristics.prpcService.uuidString.contains("0200")
        if !isV2 {
            return encryptPayload(payload)
        }
        
        guard let key = selectedKey, let iv = derivedIv else {
            logger.error("Not authenticated, no selected key or IV")
            return Data()
        }
        
        let padLength = 16 - (payload.count % 16)
        let totalLength = payload.count + padLength
        var padded = Data(count: totalLength)
        
        padded.replaceSubrange(0..<payload.count, with: payload)
        
        var padRandom = Data(count: padLength)
        _ = padRandom.withUnsafeMutableBytes {
            SecRandomCopyBytes(kSecRandomDefault, padLength, $0.baseAddress!)
        }
        padded.replaceSubrange(payload.count..<(totalLength - 1), with: padRandom.prefix(padLength - 1))
        padded[totalLength - 1] = UInt8(padLength)
        
        do {
            return try encrypt(padded, key: key, iv: iv)
        } catch {
            logger.error("Failed to encrypt PRPC V2 payload: \(error.localizedDescription)")
            return Data()
        }
    }
    
    func decryptPayload(_ encrypted: Data) -> Data {
        guard let key = selectedKey, let iv = derivedIv else {
            logger.error("Not authenticated, no selected key or IV")
            return Data()
        }
        
        do {
            let decrypted = try decrypt(encrypted, key: key, iv: iv)
            guard decrypted.count >= 17 else {
                logger.error("Decrypted payload too short: \(decrypted.count) bytes")
                return Data()
            }
            
            let padLength = Int(decrypted[decrypted.count - 1])
            let totalLength = decrypted.count
            let payloadLength = totalLength - 16 - padLength
            
            guard payloadLength >= 0, padLength >= 1, padLength <= 16 else {
                logger.error("Invalid padding length: \(padLength)")
                return Data()
            }
            
            return decrypted.subdata(in: 16..<(16 + payloadLength))
        } catch {
            logger.error("Failed to decrypt payload: \(error.localizedDescription)")
            return Data()
        }
    }
    
    func decryptPrpcPayload(_ encrypted: Data) -> Data {
        return decryptPayload(encrypted)
    }
    
    private func handleKeyGeneration(decrypted: Data, secret: Data, iv: Data) throws -> Data {
        // Extract nonce from decrypted[8..15]
        var nonce = Data(count: 16)
        for i in 0..<8 {
            nonce[i] = decrypted[i + 8]
        }
        
        // Build mirror: nonce mirrored
        var mirror = Data(count: 16)
        for i in 0..<8 {
            mirror[i] = nonce[i]
            mirror[15 - i] = nonce[i]
        }
        
        let inputs = [
            [decrypted, mirror, iv, secret],
            [mirror, iv, secret, decrypted],
            [iv, secret, decrypted, mirror],
            [secret, decrypted, mirror, iv]
        ]
        
        storedKeys.removeAll()
        for round in inputs {
            let keys = deriveKeyQuad(a: round[0], b: round[1], c: round[2], d: round[3])
            storedKeys.append(contentsOf: keys)
        }
        
        saveKeys()
        
        logger.info("Generated \(self.storedKeys.count) keys")
        
        let response = buildControlMessage(param: 2)
        return try encrypt(response, key: secret, iv: iv)
    }
    
    private func deriveKeyQuad(a: Data, b: Data, c: Data, d: Data) -> [Data] {
        var buffer = Data(count: 64)
        buffer.replaceSubrange(0..<16, with: a.prefix(16))
        buffer.replaceSubrange(16..<32, with: b.prefix(16))
        buffer.replaceSubrange(32..<48, with: c.prefix(16))
        buffer.replaceSubrange(48..<64, with: d.prefix(16))
        
        var digest = Data(count: Int(CC_SHA512_DIGEST_LENGTH))
        buffer.withUnsafeBytes { bufferBytes in
            digest.withUnsafeMutableBytes { digestBytes in
                _ = CC_SHA512(bufferBytes.baseAddress, CC_LONG(buffer.count), digestBytes.bindMemory(to: UInt8.self).baseAddress)
            }
        }
        
        return [
            digest.subdata(in: 0..<16),
            digest.subdata(in: 16..<32),
            digest.subdata(in: 32..<48),
            digest.subdata(in: 48..<64)
        ]
    }
    
    private func buildControlMessage(param: UInt8) -> Data {
        var msg = Data(count: 16)
        _ = msg.withUnsafeMutableBytes {
            SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!)
        }
        msg[2] = 0xFF
        msg[4] = param
        msg[6] = 1
        return msg
    }
    
    // MARK: - AES Crypto Helpers
    
    private func encrypt(_ data: Data, key: Data, iv: Data) throws -> Data {
        try crypt(data, key: key, iv: iv, operation: CCOperation(kCCEncrypt))
    }
    
    private func decrypt(_ data: Data, key: Data, iv: Data) throws -> Data {
        try crypt(data, key: key, iv: iv, operation: CCOperation(kCCDecrypt))
    }
    
    private func crypt(_ data: Data, key: Data, iv: Data, operation: CCOperation) throws -> Data {
        var cryptor: CCCryptorRef?
        
        // Use AES-128 if key is 16 bytes, otherwise AES-256 (TFT auth uses 16-byte keys, i.e., AES-128 CBC)
        let keyLength = key.count
        
        let status = CCCryptorCreate(
            operation,
            CCAlgorithm(kCCAlgorithmAES),
            0, // NoPadding
            [UInt8](key),
            keyLength,
            [UInt8](iv),
            &cryptor
        )
        
        guard status == kCCSuccess, let cryptorRef = cryptor else {
            throw NSError(domain: "AESChallengeAuth", code: Int(status), userInfo: [NSLocalizedDescriptionKey: "Cryptor initialization failed"])
        }
        
        defer {
            CCCryptorRelease(cryptorRef)
        }
        
        var buffer = Data(count: CCCryptorGetOutputLength(cryptorRef, data.count, true))
        var numBytesCrypted = 0
        
                let updateStatus = buffer.withUnsafeMutableBytes { bufferBytes in
            data.withUnsafeBytes { dataBytes in
                CCCryptorUpdate(
                    cryptorRef,
                    dataBytes.baseAddress,
                    dataBytes.count,
                    bufferBytes.baseAddress,
                    bufferBytes.count,
                    &numBytesCrypted
                )
            }
        }
        
        guard updateStatus == kCCSuccess else {
            throw NSError(domain: "AESChallengeAuth", code: Int(updateStatus), userInfo: [NSLocalizedDescriptionKey: "Cryptor update failed"])
        }
        
        var numBytesFinal = 0
        let finalStatus = buffer.withUnsafeMutableBytes { bufferBytes in
            CCCryptorFinal(
                cryptorRef,
                bufferBytes.baseAddress?.advanced(by: numBytesCrypted),
                bufferBytes.count - numBytesCrypted,
                &numBytesFinal
            )
        }
        
        guard finalStatus == kCCSuccess else {
            throw NSError(domain: "AESChallengeAuth", code: Int(finalStatus), userInfo: [NSLocalizedDescriptionKey: "Cryptor final failed"])
        }
        
        return buffer.prefix(numBytesCrypted + numBytesFinal)
    }
    
    func reset() {
        resetState()
    }
    
    private func resetState() {
        initialMessage = nil
        phoneRandom = nil
        derivedIv = nil
        derivedSecret = nil
        selectedKey = nil
        DispatchQueue.main.async {
            self._isAuthenticated = false
        }
        logger.info("Reset auth state")
    }
    
    func clearCredentials() {
        storedKeys.removeAll()
        UserDefaults.standard.removeObject(forKey: Self.prefsKeyCount)
        resetState()
        logger.info("Cleared all auth credentials")
    }
}
