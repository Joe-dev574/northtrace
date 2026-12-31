//
//  ConnectorSetup.swift
//  Connector
//
//  The connector's address and the Terminal command that registers it with Grok,
//  taken out of Helix 1's Services/HelixConnector.swift (Phase 9, file 101) so they're tested.
//  Changes from Helix:
//  - NorthTrace's own port, 47900 (never Helix's 47821), and its own registration name,
//    "northtrace". Helix's command first removed any registration named "helix", so reusing
//    that name would have unplugged the Helix connector people still use every day.
//  - The command is built from values (port, token), not read from a singleton.
//  - One client, Grok, registered in the user config (`~/.grok/config.toml`). Terminal and
//    Xcode both read that file. The command never uses a project scope, because a project
//    config is committed and the header would contain the token.
//

import Foundation

public nonisolated enum ConnectorSetup {

    /// The fixed port, so a client's setup never changes between launches. Never Helix's 47821:
    /// both apps run on one Mac.
    public static let port: UInt16 = 47900
    /// The name the connector is registered under in Grok's user config.
    public static let registrationName = "northtrace"

    public static func endpoint(port: UInt16 = port) -> String { "http://127.0.0.1:\(port)/mcp" }

    /// The client NorthTrace gives a setup command for.
    public enum Client: CaseIterable, Sendable {
        /// Grok in Terminal and Grok in Xcode. Both read the user config.
        case grok
    }

    /// A Terminal command that registers NorthTrace with `client`. It removes an earlier
    /// NorthTrace registration first, so it can be run again after a new token. `remove`
    /// exits 1 when the name is missing; `2>/dev/null` and `;` keep the add running.
    /// The binary is `$HOME/.grok/bin/grok`, so the paste works when Terminal has not put
    /// that folder on `PATH`.
    public static func command(for client: Client, token: String, port: UInt16 = port) -> String {
        let name = registrationName
        let url = endpoint(port: port)
        switch client {
        case .grok:
            return "G=\"$HOME/.grok/bin/grok\"; \"$G\" mcp remove --scope user \(name) 2>/dev/null; "
                + "\"$G\" mcp add --transport http --scope user \(name) \(url) "
                + "--header \"Authorization: Bearer \(token)\""
        }
    }
}
