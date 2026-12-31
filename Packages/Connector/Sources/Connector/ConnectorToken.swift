//
//  ConnectorToken.swift
//  Connector
//
//  Ported from Helix 1's Services/ConnectorToken.swift (Phase 9, file 100): the connector's
//  secret, kept in the Keychain. Claude clients send it as `Authorization: Bearer <token>`;
//  nothing else can use the connector. Changes from Helix:
//  - NorthTrace's own Keychain service, `com.tnt.northTrace.connector` (AGENTS "Identifiers"):
//    never Helix's, because both apps run on one Mac.
//  - Only "not found" makes a new token. Helix treated any read failure (a locked keychain,
//    a denied prompt) as "no token" and wrote a fresh one, which silently broke every client
//    already set up. Other errors are now reported.
//  - A failed write is reported. Helix ignored it, so `current()` could hand out a token that
//    was never stored, and a different one on every call.
//  - The token is 32 bytes from the system's secure random generator, written as 64 hex
//    characters; Helix fell back to two UUIDs if `SecRandomCopyBytes` failed.
//  - The storage is behind `ConnectorTokenStore`, so tests never touch the real Keychain.
//  - The Mac's data-protection keychain (`kSecUseDataProtectionKeychain`), which doesn't ask
//    "allow access?" again whenever a new debug build changes the app's signature.
//  Dropped: `migrateFromDefaults` (Helix's Stage 0 token in UserDefaults; NorthTrace never
//  had one).
//

import Foundation
import Security

/// Where the token is kept.
public nonisolated protocol ConnectorTokenStore: Sendable {
    /// The stored token, or `nil` when there's none yet. Throws for any other failure.
    func read() throws -> String?
    func write(_ token: String) throws
}

/// Why the token couldn't be read or stored.
public nonisolated struct ConnectorTokenError: Error, Equatable, Sendable {
    /// The Keychain's status code.
    public let status: OSStatus
}

public nonisolated enum ConnectorToken {

    public static let service = "com.tnt.northTrace.connector"
    public static let account = "token"
    /// Bytes of randomness in a token (64 hex characters).
    public static let byteCount = 32

    /// The current token, made and stored on first use. Throws when the Keychain can't be read
    /// or written; it never replaces a token it merely failed to read.
    public static func current(in store: any ConnectorTokenStore = KeychainTokenStore()) throws -> String {
        if let stored = try store.read(), !stored.isEmpty { return stored }
        return try regenerate(in: store)
    }

    /// Makes and stores a new token. Every client set up with the old one has to be given the
    /// new one.
    @discardableResult
    public static func regenerate(in store: any ConnectorTokenStore = KeychainTokenStore()) throws -> String {
        let fresh = makeToken()
        try store.write(fresh)
        return fresh
    }

    /// 32 random bytes as lower-case hex.
    static func makeToken() -> String {
        var generator = SystemRandomNumberGenerator()
        return (0..<byteCount)
            .map { _ in String(format: "%02x", UInt8.random(in: .min ... .max, using: &generator)) }
            .joined()
    }
}

/// The token in this Mac's data-protection keychain, readable after the first unlock and never
/// synced to other devices.
public nonisolated struct KeychainTokenStore: ConnectorTokenStore {

    public init() {}

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: ConnectorToken.service,
            kSecAttrAccount as String: ConnectorToken.account,
            kSecUseDataProtectionKeychain as String: true,
        ]
    }

    public func read() throws -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            guard let data = item as? Data, let text = String(data: data, encoding: .utf8) else { return nil }
            return text
        case errSecItemNotFound:
            return nil
        default:
            throw ConnectorTokenError(status: status)
        }
    }

    public func write(_ token: String) throws {
        let data = Data(token.utf8)
        let status = SecItemUpdate(baseQuery as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        switch status {
        case errSecSuccess:
            return
        case errSecItemNotFound:
            var add = baseQuery
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let added = SecItemAdd(add as CFDictionary, nil)
            guard added == errSecSuccess else { throw ConnectorTokenError(status: added) }
        default:
            throw ConnectorTokenError(status: status)
        }
    }
}
