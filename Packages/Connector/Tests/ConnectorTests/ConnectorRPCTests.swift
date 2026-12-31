//
//  ConnectorRPCTests.swift
//  ConnectorTests
//
//  What the connector answers to each MCP message, and its setup commands (Phase 9,
//  file 101), with a fake toolbox: no network, no database.
//

import Foundation
import Synchronization
import Testing
@testable import Connector

/// One tool, `echo`, that answers with its `text` argument, or fails when it's blank.
private struct EchoToolbox: ConnectorToolbox {
    var definitions: [[String: Any]] {
        [["name": "echo", "description": "Echoes text", "inputSchema": ["type": "object"]]]
    }

    func call(_ name: String, arguments: [String: Any]) throws -> String {
        guard name == "echo" else { throw ConnectorToolError.unknownTool(name) }
        guard let text = arguments["text"] as? String, !text.isEmpty else {
            throw ConnectorToolError.failed("text is required")
        }
        return text
    }
}

struct ConnectorRPCTests {

    private func handle(_ message: [String: Any]) -> (reply: [String: Any]?, event: ConnectorEvent?) {
        ConnectorRPC.handle(message, toolbox: EchoToolbox(), version: "1.0")
    }

    @Test func initializeNamesTheServerAndNegotiatesTheVersion() throws {
        let answer = handle(["jsonrpc": "2.0", "id": 1, "method": "initialize",
                             "params": ["protocolVersion": "2025-06-18", "clientInfo": ["name": "grok"]]])
        let result = try #require(answer.reply?["result"] as? [String: Any])
        #expect(result["protocolVersion"] as? String == "2025-06-18")
        let info = try #require(result["serverInfo"] as? [String: Any])
        #expect(info["name"] as? String == "northtrace")
        #expect(info["version"] as? String == "1.0")
        #expect((result["instructions"] as? String)?.contains("NorthTrace") == true)
        #expect(answer.event == .connected(client: "grok"))
    }

    @Test func notificationsGetNoAnswer() {
        let answer = handle(["jsonrpc": "2.0", "method": "notifications/initialized"])
        #expect(answer.reply == nil)
        #expect(answer.event == nil)
    }

    @Test func toolsAreListedFromTheToolbox() throws {
        let reply = try #require(handle(["jsonrpc": "2.0", "id": 2, "method": "tools/list"]).reply)
        let tools = try #require((reply["result"] as? [String: Any])?["tools"] as? [[String: Any]])
        #expect(tools.map { $0["name"] as? String } == ["echo"])
    }

    @Test func aToolCallAnswersWithText() throws {
        let answer = handle(["jsonrpc": "2.0", "id": 3, "method": "tools/call",
                             "params": ["name": "echo", "arguments": ["text": "hello"]]])
        let result = try #require(answer.reply?["result"] as? [String: Any])
        #expect(result["isError"] as? Bool == false)
        let content = try #require(result["content"] as? [[String: Any]])
        #expect(content.first?["text"] as? String == "hello")
        #expect(answer.event == .toolSucceeded("echo"))
    }

    @Test func aFailedToolSaysWhyAsAToolError() throws {
        let answer = handle(["jsonrpc": "2.0", "id": 4, "method": "tools/call", "params": ["name": "echo"]])
        let result = try #require(answer.reply?["result"] as? [String: Any])
        #expect(result["isError"] as? Bool == true)
        #expect(answer.event == .toolFailed("echo", message: "text is required"))
    }

    @Test func unknownToolsAndMethodsAreProtocolErrors() throws {
        let unknownTool = handle(["jsonrpc": "2.0", "id": 5, "method": "tools/call", "params": ["name": "nope"]])
        #expect((unknownTool.reply?["error"] as? [String: Any])?["code"] as? Int == ConnectorMCP.invalidParams)
        #expect(unknownTool.event == .unknownTool("nope"))
        let unknownMethod = handle(["jsonrpc": "2.0", "id": 6, "method": "resources/list"])
        #expect((unknownMethod.reply?["error"] as? [String: Any])?["code"] as? Int == ConnectorMCP.methodNotFound)
        let missingName = handle(["jsonrpc": "2.0", "id": 7, "method": "tools/call"])
        #expect((missingName.reply?["error"] as? [String: Any])?["code"] as? Int == ConnectorMCP.invalidParams)
    }

    @Test func pingAnswersEmpty() throws {
        let result = try #require(handle(["jsonrpc": "2.0", "id": 8, "method": "ping"]).reply?["result"] as? [String: Any])
        #expect(result.isEmpty)
    }

    // MARK: - Setup

    @Test func setupUsesNorthTracesOwnPortAndName() {
        #expect(ConnectorSetup.port != 47821)
        #expect(ConnectorSetup.endpoint() == "http://127.0.0.1:47900/mcp")
        let command = ConnectorSetup.command(for: .grok, token: "abc")
        #expect(command.contains("$HOME/.grok/bin/grok"))
        #expect(command.contains("mcp remove --scope user northtrace"))
        #expect(command.contains("mcp add --transport http --scope user northtrace http://127.0.0.1:47900/mcp"))
        #expect(command.contains("Authorization: Bearer abc"))
        #expect(!command.contains("claude"))
        #expect(!command.contains("CLAUDE_CONFIG_DIR"))
        #expect(!command.contains("helix"))
    }
}

/// The server's switch and token, without listening (a test host never listens).
@MainActor
struct ConnectorServerTests {

    private func defaults() throws -> UserDefaults {
        let name = "ConnectorServerTests-\(UUID().uuidString)"
        return try #require(UserDefaults(suiteName: name))
    }

    @Test func itStaysOffInATestHostEvenWhenTurnedOn() throws {
        let server = ConnectorServer(defaults: try defaults(), tokenStore: StubStore(), version: "1.0", isTestHost: true)
        server.startIfEnabled(toolbox: EmptyConnectorToolbox())
        server.setEnabled(true)
        #expect(server.isEnabled)
        #expect(server.state == .off)
    }

    @Test func regeneratingTheTokenIsRecorded() throws {
        let server = ConnectorServer(defaults: try defaults(), tokenStore: StubStore(), version: "1.0", isTestHost: true)
        let before = try server.currentToken()
        try server.regenerateToken()
        #expect(try server.currentToken() != before)
        #expect(server.activity.first?.event == .tokenReplaced)
    }
}

/// A token store in memory for the server tests.
private nonisolated final class StubStore: ConnectorTokenStore {
    private let token = Mutex<String?>(nil)
    func read() throws -> String? { token.withLock { $0 } }
    func write(_ token: String) throws { self.token.withLock { $0 = token } }
}
