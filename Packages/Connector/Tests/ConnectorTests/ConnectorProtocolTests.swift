//
//  ConnectorProtocolTests.swift
//  ConnectorTests
//
//  Ported from Helix 1's HelixConnectorProtocolTests (Phase 9, file 99), plus tests for the
//  hardening: constant-time token checks, unreadable origins, the Host check and chunked bodies.
//

import Foundation
import Testing
@testable import Connector

struct ConnectorProtocolTests {

    private func raw(_ text: String) -> Data { Data(text.utf8) }

    private func post(body: String, headers: String = "") -> Data {
        raw("POST /mcp HTTP/1.1\r\nHost: 127.0.0.1:47900\r\n\(headers)Content-Length: \(body.utf8.count)\r\n\r\n\(body)")
    }

    private func request(_ headers: [String: String]) -> ConnectorHTTPRequest {
        ConnectorHTTPRequest(method: "POST", path: "/mcp", headers: headers, body: Data())
    }

    @Test func aCompleteRequestParsesWithLowerCasedHeadersAndItsBody() throws {
        let parsed = ConnectorHTTP.parse(post(body: "{}", headers: "Authorization: Bearer abc\r\n"))
        guard case .request(let request) = parsed else {
            Issue.record("Expected a request, got \(parsed)")
            return
        }
        #expect(request.method == "POST")
        #expect(request.path == "/mcp")
        #expect(request.headers["authorization"] == "Bearer abc")
        #expect(request.body == raw("{}"))
    }

    @Test func waitsForTheRestOfTheHeadersAndTheBody() {
        #expect(ConnectorHTTP.parse(raw("POST /mcp HTTP/1.1\r\nContent-Length: 10\r\n")) == .incomplete)
        #expect(ConnectorHTTP.parse(raw("POST /mcp HTTP/1.1\r\nContent-Length: 10\r\n\r\n{}")) == .incomplete)
    }

    @Test func oversizedMalformedOrChunkedRequestsAreRefused() {
        let tooBig = ConnectorHTTP.maxBodyBytes + 1
        #expect(ConnectorHTTP.parse(raw("POST /mcp HTTP/1.1\r\nContent-Length: \(tooBig)\r\n\r\n")) == .invalid)
        #expect(ConnectorHTTP.parse(raw("POST /mcp HTTP/1.1\r\nContent-Length: -4\r\n\r\n")) == .invalid)
        #expect(ConnectorHTTP.parse(raw("GARBAGE\r\n\r\n")) == .invalid)
        #expect(ConnectorHTTP.parse(raw("POST /mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n2\r\n{}\r\n0\r\n\r\n")) == .invalid)
        let hugeHeaders = "POST /mcp HTTP/1.1\r\nX-Pad: " + String(repeating: "a", count: ConnectorHTTP.maxHeaderBytes) + "\r\n\r\n"
        #expect(ConnectorHTTP.parse(raw(hugeHeaders)) == .invalid)
    }

    @Test func aResponseCarriesItsLengthAndClosesTheConnection() {
        let text = String(decoding: ConnectorHTTP.response(status: 200, reason: "OK", body: raw("{}")), as: UTF8.self)
        #expect(text.hasPrefix("HTTP/1.1 200 OK\r\n"))
        #expect(text.contains("Content-Type: application/json\r\n"))
        #expect(text.contains("Content-Length: 2\r\nConnection: close\r\n\r\n{}"))
        let empty = String(decoding: ConnectorHTTP.response(status: 202, reason: "Accepted"), as: UTF8.self)
        #expect(!empty.contains("Content-Type"))
    }

    @Test func onlyTheExactBearerTokenIsAccepted() {
        #expect(ConnectorHTTP.isAuthorized(request(["authorization": "Bearer secret"]), token: "secret"))
        #expect(ConnectorHTTP.isAuthorized(request(["authorization": "bearer secret"]), token: "secret"))
        #expect(!ConnectorHTTP.isAuthorized(request(["authorization": "Bearer secre"]), token: "secret"))
        #expect(!ConnectorHTTP.isAuthorized(request(["authorization": "Bearer secrets"]), token: "secret"))
        #expect(!ConnectorHTTP.isAuthorized(request(["authorization": "Basic secret"]), token: "secret"))
        #expect(!ConnectorHTTP.isAuthorized(request(["authorization": "Bearer other"]), token: "secret"))
        #expect(!ConnectorHTTP.isAuthorized(request([:]), token: "secret"))
        #expect(!ConnectorHTTP.isAuthorized(request(["authorization": "Bearer "]), token: ""))
    }

    @Test func theTokenComparisonLooksAtEveryByte() {
        #expect(ConnectorHTTP.constantTimeEquals(Array("abc".utf8), Array("abc".utf8)))
        #expect(!ConnectorHTTP.constantTimeEquals(Array("abc".utf8), Array("abd".utf8)))
        #expect(!ConnectorHTTP.constantTimeEquals(Array("abc".utf8), Array("abcd".utf8)))
        #expect(!ConnectorHTTP.constantTimeEquals([], Array("a".utf8)))
        #expect(ConnectorHTTP.constantTimeEquals([], []))
    }

    @Test func pagesFromOtherSitesAndUnreadableOriginsAreBlocked() {
        #expect(ConnectorHTTP.isAllowedOrigin(request([:])))
        #expect(ConnectorHTTP.isAllowedOrigin(request(["origin": "http://localhost:3000"])))
        #expect(ConnectorHTTP.isAllowedOrigin(request(["origin": "http://127.0.0.1"])))
        #expect(ConnectorHTTP.isAllowedOrigin(request(["origin": "http://[::1]:8080"])))
        #expect(!ConnectorHTTP.isAllowedOrigin(request(["origin": "https://evil.example"])))
        #expect(!ConnectorHTTP.isAllowedOrigin(request(["origin": "null"])))
        #expect(!ConnectorHTTP.isAllowedOrigin(request(["origin": "http://localhost.evil.example"])))
    }

    @Test func theHostMustBeThisMac() {
        #expect(ConnectorHTTP.isAllowedHost(request(["host": "127.0.0.1:47900"])))
        #expect(ConnectorHTTP.isAllowedHost(request(["host": "localhost:47900"])))
        #expect(ConnectorHTTP.isAllowedHost(request(["host": "[::1]:47900"])))
        #expect(!ConnectorHTTP.isAllowedHost(request(["host": "rebound.evil.example:47900"])))
        #expect(!ConnectorHTTP.isAllowedHost(request([:])))
    }

    @Test func theProtocolVersionEchoesAKnownOneOtherwiseTheNewest() {
        #expect(ConnectorMCP.negotiatedVersion(requested: "2025-06-18") == "2025-06-18")
        #expect(ConnectorMCP.negotiatedVersion(requested: "1999-01-01") == ConnectorMCP.supportedVersions[0])
        #expect(ConnectorMCP.negotiatedVersion(requested: nil) == ConnectorMCP.supportedVersions[0])
    }
}
