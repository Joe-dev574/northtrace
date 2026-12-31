//
//  ConnectorTokenTests.swift
//  ConnectorTests
//
//  The connector's token (Phase 9, file 100), against an in-memory store: tests never touch
//  the real Keychain.
//

import Foundation
import Security
import Synchronization
import Testing
@testable import Connector

/// A token store in memory, which can be told to fail.
private nonisolated final class MemoryTokenStore: ConnectorTokenStore {
    private let state = Mutex<(token: String?, readError: OSStatus?, writeError: OSStatus?, writes: Int)>(
        (nil, nil, nil, 0))

    init(token: String? = nil, readError: OSStatus? = nil, writeError: OSStatus? = nil) {
        state.withLock { $0 = (token, readError, writeError, 0) }
    }

    var token: String? { state.withLock { $0.token } }
    var writes: Int { state.withLock { $0.writes } }

    func read() throws -> String? {
        try state.withLock { state in
            if let error = state.readError { throw ConnectorTokenError(status: error) }
            return state.token
        }
    }

    func write(_ token: String) throws {
        try state.withLock { state in
            if let error = state.writeError { throw ConnectorTokenError(status: error) }
            state.token = token
            state.writes += 1
        }
    }
}

struct ConnectorTokenTests {

    @Test func theFirstCallMakesAndStoresATokenAndLaterCallsKeepIt() throws {
        let store = MemoryTokenStore()
        let first = try ConnectorToken.current(in: store)
        #expect(store.token == first)
        #expect(try ConnectorToken.current(in: store) == first)
        #expect(store.writes == 1)
    }

    @Test func aTokenIs64HexCharactersAndNeverRepeats() {
        let token = ConnectorToken.makeToken()
        #expect(token.count == ConnectorToken.byteCount * 2)
        #expect(token.allSatisfy { $0.isHexDigit && !$0.isUppercase })
        #expect(ConnectorToken.makeToken() != token)
    }

    @Test func regenerateReplacesTheStoredToken() throws {
        let store = MemoryTokenStore(token: "old")
        let fresh = try ConnectorToken.regenerate(in: store)
        #expect(fresh != "old")
        #expect(store.token == fresh)
    }

    @Test func aReadFailureNeverReplacesTheToken() {
        let store = MemoryTokenStore(token: "kept", readError: errSecInteractionNotAllowed)
        #expect(throws: ConnectorTokenError(status: errSecInteractionNotAllowed)) {
            try ConnectorToken.current(in: store)
        }
        #expect(store.token == "kept")
        #expect(store.writes == 0)
    }

    @Test func aWriteFailureIsReportedNotHandedOut() {
        let store = MemoryTokenStore(writeError: errSecMissingEntitlement)
        #expect(throws: ConnectorTokenError(status: errSecMissingEntitlement)) {
            try ConnectorToken.current(in: store)
        }
    }

    @Test func theServiceIsNorthTracesOwn() {
        #expect(ConnectorToken.service == "com.tnt.northTrace.connector")
    }
}
