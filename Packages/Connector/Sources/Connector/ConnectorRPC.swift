//
//  ConnectorRPC.swift
//  Connector
//
//  The JSON-RPC side of Helix 1's Services/HelixConnector.swift (Phase 9, file 101), taken out
//  of the server so it's tested without a network: what the connector answers to each MCP
//  message. The server (ConnectorServer) only moves bytes. Changes from Helix:
//  - The tools are behind `ConnectorToolbox`, which the app supplies (files 102–103 fill it);
//    the server never sees the database.
//  - What happened is returned as a fact (`ConnectorEvent`) for the activity list, worded by
//    the Settings pane, instead of English sentences built here.
//  - The server is "northtrace" / "NorthTrace", with NorthTrace's own instructions.
//

import Foundation

/// The tools the connector offers. The app supplies them; they run on the main actor against
/// its one main context (AGENTS "Claude connector").
@MainActor
public protocol ConnectorToolbox {
    /// Each tool's MCP definition: `name`, `title`, `description`, `inputSchema`.
    var definitions: [[String: Any]] { get }
    /// Runs a tool and returns its answer as compact Markdown. Throws `ConnectorToolError`.
    func call(_ name: String, arguments: [String: Any]) throws -> String
}

/// Why a tool call failed.
public nonisolated enum ConnectorToolError: Error, Equatable, Sendable {
    /// No tool has this name.
    case unknownTool(String)
    /// The arguments were wrong, or the change isn't allowed; the message says why, for Claude.
    case failed(String)

    public var message: String {
        switch self {
        case .unknownTool(let name): "Unknown tool \(name)"
        case .failed(let message): message
        }
    }
}

/// A toolbox with no tools, until the tools are ported (files 102–103).
public struct EmptyConnectorToolbox: ConnectorToolbox {
    public init() {}
    public var definitions: [[String: Any]] { [] }
    public func call(_ name: String, arguments: [String: Any]) throws -> String {
        throw ConnectorToolError.unknownTool(name)
    }
}

/// Something the activity list shows. A fact: the Settings pane words it.
public nonisolated enum ConnectorEvent: Equatable, Sendable {
    /// A client connected, naming itself.
    case connected(client: String)
    case toolSucceeded(String)
    case toolFailed(String, message: String)
    case unknownTool(String)
    /// A request with a wrong or missing token was refused.
    case refusedToken
    /// A request from a web page, or for another host, was refused.
    case refusedOrigin
    /// A new token was made; clients need the setup command again.
    case tokenReplaced
}

@MainActor
public enum ConnectorRPC {

    /// What the server says about itself in `initialize`.
    public static let serverName = "northtrace"
    public static let serverTitle = "NorthTrace"
    public static let instructions = """
        NorthTrace is the user's notes, tasks, projects and Dev module (build plans, issues, \
        decisions, releases) on this Mac. Every item has an id; list and search tools return ids \
        that get_… tools take. Before working on a build plan, read its Constitution. You may log \
        issues, decisions, plan tasks and plan notes, and create or add to notes and tasks, as you \
        work. Ask the user before changing a plan's stage, marking a release released, recording \
        App Review results, replacing a note's whole text, or moving anything to the Trash. \
        Nothing is deleted for good; every change is one undo step in NorthTrace.
        """

    /// The reply to one JSON-RPC message, or `nil` for a notification (no `id`) or a response the
    /// client sends back; neither gets an answer. `event` is what the activity list records.
    public static func handle(_ message: [String: Any], toolbox: any ConnectorToolbox,
                              version: String) -> (reply: [String: Any]?, event: ConnectorEvent?) {
        guard let method = message["method"] as? String, let id = message["id"] else { return (nil, nil) }
        let params = message["params"] as? [String: Any] ?? [:]

        switch method {
        case "initialize":
            let client = (params["clientInfo"] as? [String: Any])?["name"] as? String ?? ""
            return (result(id: id, [
                "protocolVersion": ConnectorMCP.negotiatedVersion(requested: params["protocolVersion"] as? String),
                "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": ["name": serverName, "title": serverTitle, "version": version],
                "instructions": instructions,
            ]), .connected(client: client))
        case "ping":
            return (result(id: id, [:]), nil)
        case "tools/list":
            return (result(id: id, ["tools": toolbox.definitions]), nil)
        case "tools/call":
            guard let name = params["name"] as? String else {
                return (error(id: id, code: ConnectorMCP.invalidParams, message: "Missing tool name"), nil)
            }
            return call(name, arguments: params["arguments"] as? [String: Any] ?? [:], id: id, toolbox: toolbox)
        default:
            return (error(id: id, code: ConnectorMCP.methodNotFound, message: "Unknown method \(method)"), nil)
        }
    }

    private static func call(_ name: String, arguments: [String: Any], id: Any,
                             toolbox: any ConnectorToolbox) -> (reply: [String: Any]?, event: ConnectorEvent?) {
        do {
            let text = try toolbox.call(name, arguments: arguments)
            return (toolResult(id: id, text: text, isError: false), .toolSucceeded(name))
        } catch ConnectorToolError.unknownTool(let unknown) {
            return (error(id: id, code: ConnectorMCP.invalidParams, message: "Unknown tool \(unknown)"), .unknownTool(unknown))
        } catch let failure as ConnectorToolError {
            return (toolResult(id: id, text: failure.message, isError: true), .toolFailed(name, message: failure.message))
        } catch {
            return (toolResult(id: id, text: error.localizedDescription, isError: true),
                    .toolFailed(name, message: error.localizedDescription))
        }
    }

    // MARK: - Messages

    static func toolResult(id: Any, text: String, isError: Bool) -> [String: Any] {
        result(id: id, ["content": [["type": "text", "text": text]], "isError": isError])
    }

    static func result(id: Any, _ result: [String: Any]) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "result": result]
    }

    public static func error(id: Any, code: Int, message: String) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]
    }
}
