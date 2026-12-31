//
//  ConnectorServer.swift
//  Connector
//
//  Ported from Helix 1's Services/HelixConnector.swift (Phase 9, file 101): the Claude
//  connector, a small MCP server inside NorthTrace, so Claude (in Xcode, or Claude Code in any
//  editor) can read and update NorthTrace on the person's Claude subscription. It listens on
//  127.0.0.1 only, so nothing off this Mac can reach it, and every request must carry the
//  connector's token. Tools run on the main actor against the app's one main context
//  (`ConnectorToolbox`), so changes appear in the open window and follow the screens' rules.
//  Off until it's turned on (Settings, file 104; until then the debug-only File menu).
//
//  Changes from Helix:
//  - Its own port (`ConnectorSetup.port`, 47900), never Helix's 47821.
//  - The audit's hardening: a connection that hasn't sent a whole request within
//    `idleTimeout` is closed, and at most `maxConnections` are open at once (a client that
//    opens connections and never finishes them can't tie the app up). Every request's Host is
//    checked (DNS rebinding), and the token check is constant-time (ConnectorProtocol).
//  - The token is read once when the server starts and kept, not read from the Keychain on
//    every request; if it can't be read the server says so (`Failure.tokenUnavailable`) and
//    never makes a new one in its place.
//  - What happened is kept as facts (`ConnectorEvent`) for the Settings pane to word.
//  - The JSON-RPC answers are `ConnectorRPC` (tested); the setup commands `ConnectorSetup`.
//  - It never starts inside a test host (AGENTS "Tests").
//  Dropped: Helix's one-time move of its Stage 0 token.
//

import Design
import Foundation
import Network
import Observation
import OSLog

@MainActor
@Observable
public final class ConnectorServer {

    /// UserDefaults key for "Allow Claude to use NorthTrace" (this Mac only).
    public static let enabledKey = "connector.enabled"
    /// A connection that hasn't sent a whole request by then is closed.
    public static let idleTimeout: Duration = .seconds(10)
    /// More connections than this at once are turned away.
    public static let maxConnections = 16
    /// How many activity rows are kept.
    public static let maxActivity = 50

    /// Where the server stands. A fact: the Settings pane words it.
    public enum State: Equatable, Sendable {
        case off
        case listening
        case failed(Failure)
    }

    public enum Failure: Equatable, Sendable {
        /// Another program (or another copy of the app) is using the port.
        case portInUse(UInt16)
        /// The token couldn't be read from or saved to the Keychain (its status code).
        case tokenUnavailable(OSStatus)
        case other(String)
    }

    /// One row of the activity list, newest first.
    public struct Activity: Identifiable, Equatable, Sendable {
        public let id = UUID()
        public let date: Date
        public let event: ConnectorEvent
    }

    public private(set) var state: State = .off
    public private(set) var activity: [Activity] = []
    public private(set) var isEnabled: Bool

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let tokenStore: any ConnectorTokenStore
    @ObservationIgnored private let port: UInt16
    @ObservationIgnored private let version: String
    @ObservationIgnored private let isTestHost: Bool
    @ObservationIgnored private var toolbox: (any ConnectorToolbox)?
    @ObservationIgnored private var listener: NWListener?
    @ObservationIgnored private var token = ""
    @ObservationIgnored private var openConnections = 0

    public init(defaults: UserDefaults = .standard, tokenStore: any ConnectorTokenStore = KeychainTokenStore(),
                port: UInt16 = ConnectorSetup.port, version: String,
                isTestHost: Bool = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil) {
        self.defaults = defaults
        self.tokenStore = tokenStore
        self.port = port
        self.version = version
        self.isTestHost = isTestHost
        self.isEnabled = defaults.bool(forKey: Self.enabledKey)
    }

    // MARK: - On and off

    /// Called once at launch with the app's tools. Starts listening only if it's turned on on
    /// this Mac, and never in a test host.
    public func startIfEnabled(toolbox: any ConnectorToolbox) {
        self.toolbox = toolbox
        isEnabled = defaults.bool(forKey: Self.enabledKey)
        if isEnabled { start() }
    }

    public func setEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.enabledKey)
        isEnabled = enabled
        if enabled { start() } else { stop() }
    }

    // MARK: - Token and setup

    /// The token clients must send. Makes one on first use.
    public func currentToken() throws -> String {
        let current = try ConnectorToken.current(in: tokenStore)
        token = current
        return current
    }

    /// Makes a new token. Clients set up with the old one stop working until they're given the
    /// setup command again.
    public func regenerateToken() throws {
        token = try ConnectorToken.regenerate(in: tokenStore)
        record(.tokenReplaced)
    }

    /// The Terminal command that registers NorthTrace with `client`.
    public func setupCommand(for client: ConnectorSetup.Client) throws -> String {
        ConnectorSetup.command(for: client, token: try currentToken(), port: port)
    }

    // MARK: - Listening

    private func start() {
        guard listener == nil, toolbox != nil, !isTestHost else { return }
        do {
            token = try ConnectorToken.current(in: tokenStore)
        } catch let error as ConnectorTokenError {
            state = .failed(.tokenUnavailable(error.status))
            AppLog.connector.error("Connector token unavailable: \(error.status)")
            return
        } catch {
            state = .failed(.other(error.localizedDescription))
            return
        }

        guard let endpointPort = NWEndpoint.Port(rawValue: port) else { return }
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: endpointPort)
        parameters.allowLocalEndpointReuse = true
        do {
            let listener = try NWListener(using: parameters)
            listener.newConnectionHandler = { [weak self] connection in
                MainActor.assumeIsolated { self?.accept(connection) }
            }
            listener.stateUpdateHandler = { [weak self] state in
                MainActor.assumeIsolated { self?.listenerChanged(state) }
            }
            listener.start(queue: .main)
            self.listener = listener
        } catch {
            state = .failed(.other(error.localizedDescription))
            AppLog.connector.error("Connector could not start: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func stop() {
        listener?.cancel()
        listener = nil
        state = .off
    }

    private func listenerChanged(_ newState: NWListener.State) {
        switch newState {
        case .ready:
            state = .listening
            AppLog.connector.info("Connector listening on \(ConnectorSetup.endpoint(port: self.port), privacy: .public)")
        case .failed(let error):
            listener?.cancel()
            listener = nil
            if case .posix(.EADDRINUSE) = error {
                state = .failed(.portInUse(port))
            } else {
                state = .failed(.other(error.localizedDescription))
            }
            AppLog.connector.error("Connector failed: \(error.localizedDescription, privacy: .public)")
        default:
            break
        }
    }

    // MARK: - Connections

    private func accept(_ connection: NWConnection) {
        guard openConnections < Self.maxConnections else {
            connection.cancel()
            return
        }
        openConnections += 1
        connection.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated {
                switch state {
                case .cancelled, .failed: self?.openConnections -= 1
                default: break
                }
            }
        }
        connection.start(queue: .main)
        // A client that never finishes its request is cut off.
        Task { @MainActor in
            try? await Task.sleep(for: Self.idleTimeout)
            connection.cancel()
        }
        receive(on: connection, buffer: Data())
    }

    /// Gathers bytes until one whole request has arrived, answers it, then closes the connection.
    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            MainActor.assumeIsolated {
                guard let self else { connection.cancel(); return }
                var buffer = buffer
                if let data { buffer.append(data) }
                switch ConnectorHTTP.parse(buffer) {
                case .incomplete:
                    if isComplete || error != nil {
                        connection.cancel()
                    } else {
                        self.receive(on: connection, buffer: buffer)
                    }
                case .invalid:
                    self.send(ConnectorHTTP.response(status: 400, reason: "Bad Request"), on: connection)
                case .request(let request):
                    self.send(self.respond(to: request), on: connection)
                }
            }
        }
    }

    private func send(_ data: Data, on connection: NWConnection) {
        connection.send(content: data, completion: .contentProcessed { _ in connection.cancel() })
    }

    // MARK: - HTTP → MCP

    private func respond(to request: ConnectorHTTPRequest) -> Data {
        guard ConnectorHTTP.isAllowedHost(request), ConnectorHTTP.isAllowedOrigin(request) else {
            record(.refusedOrigin)
            return ConnectorHTTP.response(status: 403, reason: "Forbidden")
        }
        guard request.path == "/mcp" else {
            return ConnectorHTTP.response(status: 404, reason: "Not Found")
        }
        guard ConnectorHTTP.isAuthorized(request, token: token) else {
            record(.refusedToken)
            return ConnectorHTTP.response(status: 401, reason: "Unauthorized")
        }
        guard request.method == "POST" else {
            // No server-started stream; MCP clients accept 405 here.
            return ConnectorHTTP.response(status: 405, reason: "Method Not Allowed")
        }
        guard let message = try? JSONSerialization.jsonObject(with: request.body) as? [String: Any] else {
            return json(ConnectorRPC.error(id: NSNull(), code: ConnectorMCP.parseError, message: "Parse error"))
        }
        let answer = ConnectorRPC.handle(message, toolbox: toolbox ?? EmptyConnectorToolbox(), version: version)
        if let event = answer.event { record(event) }
        guard let reply = answer.reply else {
            return ConnectorHTTP.response(status: 202, reason: "Accepted")
        }
        return json(reply)
    }

    private func json(_ object: [String: Any]) -> Data {
        let body = (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
        return ConnectorHTTP.response(status: 200, reason: "OK", body: body)
    }

    // MARK: - Activity

    private func record(_ event: ConnectorEvent) {
        activity.insert(Activity(date: .now, event: event), at: 0)
        if activity.count > Self.maxActivity { activity.removeLast(activity.count - Self.maxActivity) }
    }
}
