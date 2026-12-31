//
//  UUID+Derived.swift
//  Core
//
//  A UUID worked out from a name (version 5 style, SHA-256), for records two devices may
//  make on their own: both get the same id, so DuplicateRepair merges them instead of keeping
//  two. Used for tasks made from a reminder (file 77) and daily notes (file 87b).
//

import CryptoKit
import Foundation

nonisolated extension UUID {
    /// The same UUID for the same `name`, on every device.
    static func derived(from name: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data(name.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50 // version 5 (name-based)
        bytes[8] = (bytes[8] & 0x3F) | 0x80 // RFC 4122 variant
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
