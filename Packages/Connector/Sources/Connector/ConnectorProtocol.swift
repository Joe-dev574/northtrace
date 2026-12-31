//
//  ConnectorProtocol.swift
//  Connector
//
//  Ported from Helix 1's Services/HelixConnectorProtocol.swift (Phase 9, file 99): the pure
//  rules of the Claude connector's wire format. No networking and no SwiftData here, so every
//  rule is tested.
//
//  Wire format (MCP "Streamable HTTP", JSON responses only):
//    POST /mcp, body = one JSON-RPC 2.0 message.
//    Requests (with an `id`) get a JSON-RPC response; notifications (no `id`) get
//    `202 Accepted` with no body.
//
//  Changes from Helix (the audit's hardening, AGENTS "Claude connector"):
//  - The bearer token is compared in constant time, so the time a check takes says nothing
//    about how much of a guessed token was right. Helix compared with `==`. The scheme name
//    ("Bearer") is matched in any case, as HTTP specifies.
//  - An `Origin` that can't be read (for example `null`, which sandboxed and `file://` pages
//    send) is refused. Helix let any unreadable origin through. No `Origin` at all, as from
//    Claude Code or Xcode, is still fine.
//  - The `Host` header must name this Mac (localhost, 127.0.0.1 or [::1]); a page that has
//    rebound its own domain to 127.0.0.1 (DNS rebinding) is refused, as the MCP spec advises.
//  - A body sent in chunks (`Transfer-Encoding`) is refused. Helix ignored the header and read
//    such a body as empty.
//

import Foundation

/// One parsed HTTP/1.1 request.
public nonisolated struct ConnectorHTTPRequest: Equatable, Sendable {
    public let method: String
    public let path: String
    /// Header names in lower case.
    public let headers: [String: String]
    public let body: Data

    public init(method: String, path: String, headers: [String: String], body: Data) {
        self.method = method
        self.path = path
        self.headers = headers
        self.body = body
    }
}

public nonisolated enum ConnectorHTTPParse: Equatable, Sendable {
    /// More bytes are needed.
    case incomplete
    case request(ConnectorHTTPRequest)
    case invalid
}

public nonisolated enum ConnectorHTTP {

    /// The largest request body accepted. Notes can be long, but a connector call is never
    /// megabytes; anything bigger is refused.
    public static let maxBodyBytes = 4 * 1024 * 1024
    /// The largest header block accepted.
    public static let maxHeaderBytes = 64 * 1024

    /// Parses `data` as one HTTP request. Returns `.incomplete` until the headers and the whole
    /// `Content-Length` body have arrived.
    public static func parse(_ data: Data) -> ConnectorHTTPParse {
        let separator = Data("\r\n\r\n".utf8)
        guard let headerEnd = data.range(of: separator) else {
            return data.count > maxHeaderBytes ? .invalid : .incomplete
        }
        guard headerEnd.lowerBound - data.startIndex <= maxHeaderBytes,
              let head = String(data: data[data.startIndex..<headerEnd.lowerBound], encoding: .utf8) else {
            return .invalid
        }
        let lines = head.components(separatedBy: "\r\n")
        let requestLine = lines[0].split(separator: " ")
        guard requestLine.count >= 2 else { return .invalid }

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[name] = value
        }
        // Bodies in chunks aren't supported; reading one as empty would run the wrong request.
        guard headers["transfer-encoding"] == nil else { return .invalid }

        let length = Int(headers["content-length"] ?? "0") ?? -1
        guard length >= 0, length <= maxBodyBytes else { return .invalid }
        let bodyStart = headerEnd.upperBound
        guard data.count - (bodyStart - data.startIndex) >= length else { return .incomplete }
        let body = data[bodyStart..<(bodyStart + length)]

        return .request(ConnectorHTTPRequest(
            method: String(requestLine[0]),
            path: String(requestLine[1]),
            headers: headers,
            body: Data(body)
        ))
    }

    /// A response. Always `Connection: close`: one request per connection keeps the server
    /// simple, and clients reconnect cheaply over loopback.
    public static func response(status: Int, reason: String, body: Data = Data(),
                                contentType: String? = "application/json") -> Data {
        var head = "HTTP/1.1 \(status) \(reason)\r\n"
        if let contentType, !body.isEmpty { head += "Content-Type: \(contentType)\r\n" }
        head += "Content-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        return Data(head.utf8) + body
    }

    /// `true` when the request carries `Authorization: Bearer <token>` with exactly this token.
    /// An empty token accepts nothing.
    public static func isAuthorized(_ request: ConnectorHTTPRequest, token: String) -> Bool {
        guard !token.isEmpty, let value = request.headers["authorization"] else { return false }
        let parts = value.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard parts.count == 2, parts[0].lowercased() == "bearer" else { return false }
        return constantTimeEquals(Array(parts[1].utf8), Array(token.utf8))
    }

    /// Compares two byte strings in a time that depends only on their lengths, never on where
    /// they first differ.
    static func constantTimeEquals(_ lhs: [UInt8], _ rhs: [UInt8]) -> Bool {
        var difference = UInt8(lhs.count == rhs.count ? 0 : 1)
        let count = max(lhs.count, rhs.count)
        for index in 0..<count {
            let left = index < lhs.count ? lhs[index] : 0
            let right = index < rhs.count ? rhs[index] : 0
            difference |= left ^ right
        }
        return difference == 0
    }

    /// MCP asks servers to refuse cross-site browser requests. Clients like Claude Code and
    /// Xcode send no `Origin`; a local page's origin is fine; anything else, including an origin
    /// that can't be read, is refused.
    public static func isAllowedOrigin(_ request: ConnectorHTTPRequest) -> Bool {
        guard let origin = request.headers["origin"] else { return true }
        guard let host = URL(string: origin)?.host() else { return false }
        return isLoopback(host)
    }

    /// The `Host` header must name this Mac, so a page that rebinds its own domain to 127.0.0.1
    /// (DNS rebinding) is refused. A request with no `Host` (HTTP/1.0) is refused too.
    public static func isAllowedHost(_ request: ConnectorHTTPRequest) -> Bool {
        guard let host = request.headers["host"], !host.isEmpty,
              let name = URL(string: "http://\(host)")?.host() else { return false }
        return isLoopback(name)
    }

    static func isLoopback(_ host: String) -> Bool {
        let bare = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]")).lowercased()
        return bare == "localhost" || bare == "127.0.0.1" || bare == "::1"
    }
}

// MARK: - MCP

public nonisolated enum ConnectorMCP {

    /// The protocol versions this server speaks, newest first. A version the client asks for
    /// that we know is echoed; otherwise we offer our newest.
    public static let supportedVersions = ["2025-11-25", "2025-06-18", "2025-03-26"]

    public static func negotiatedVersion(requested: String?) -> String {
        if let requested, supportedVersions.contains(requested) { return requested }
        return supportedVersions[0]
    }

    // JSON-RPC error codes.
    public static let parseError = -32700
    public static let invalidRequest = -32600
    public static let methodNotFound = -32601
    public static let invalidParams = -32602
}
