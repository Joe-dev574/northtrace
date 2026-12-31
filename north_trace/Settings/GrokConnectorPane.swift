//
//  GrokConnectorPane.swift
//  north_trace
//
//  Settings ▸ Grok, ported from Helix 1's Views/Settings/ClaudeConnectorPane.swift (Phase 9,
//  file 104). Turns the connector on or off on this Mac, copies the one Grok setup command,
//  shows what Grok has done since NorthTrace opened, and makes a new token. Changes from Helix:
//  - The server's state, failures and activity are facts (`ConnectorServer.Failure`,
//    `ConnectorEvent`) worded here, so they're translatable; Helix's server kept English text.
//  - One client: Grok in Terminal and Grok in Xcode share the user config, so there is one row.
//  - A failure to read or make the token is said in an alert; Helix's token calls couldn't fail.
//  - Colours come from the theme (`tint`, `Color.attention`); Helix used `.green`.
//  - The setup row is on while the connector is off, too: copying first and turning it on
//    second works, and a disabled button with a tooltip taught nothing.
//

import AppKit
import Connector
import Design
import SwiftUI

struct GrokConnectorPane: View {
    let connector: ConnectorServer

    @AppStorage(WorkspaceTheme.storageKey) private var storedTheme = WorkspaceTheme.defaultTheme.rawValue
    @State private var copied: ConnectorSetup.Client?
    @State private var confirmsNewToken = false
    @State private var tokenProblem: String?

    private var theme: WorkspaceTheme { WorkspaceTheme(storedValue: storedTheme) }

    var body: some View {
        Form {
            Section {
                Toggle("Allow Grok to Use NorthTrace", isOn: Binding(
                    get: { connector.isEnabled },
                    set: { connector.setEnabled($0) }
                ))
                LabeledContent("Status") { status }
            } footer: {
                Text("Grok can reach NorthTrace only while NorthTrace is open. The connection stays on this Mac and needs a secret token, so nothing else on your network can use it.")
            }

            Section {
                setupRow(.grok, title: "Grok",
                         detail: "For Grok in Terminal and Grok in Xcode. Paste it into Terminal and press Return, then start a new conversation.")
            } header: {
                Text("Set Up Grok")
            } footer: {
                Text("The setup holds your secret token, so don’t share it. After making a new token, copy and run the setup again.")
            }

            Section {
                if connector.activity.isEmpty {
                    Text("Nothing yet. Once Grok is set up, ask it something like “What’s in NorthTrace today?”")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(connector.activity.prefix(15)) { item in
                        ConnectorActivityRow(item: item)
                    }
                }
            } header: {
                Text("Recent Activity")
            } footer: {
                Text("Kept until NorthTrace quits.")
            }

            Section {
                Button("Make New Token…", role: .destructive) { confirmsNewToken = true }
                    .confirmationDialog("Make a new token?", isPresented: $confirmsNewToken, titleVisibility: .visible) {
                        Button("Make New Token", role: .destructive) { makeNewToken() }
                    } message: {
                        Text("Grok can’t reach NorthTrace until you copy and run the setup again.")
                    }
            } footer: {
                Text("Use this if a setup was shared by mistake.")
            }
        }
        .formStyle(.grouped)
        .alert("The connector’s token isn’t available", isPresented: Binding(
            get: { tokenProblem != nil },
            set: { if !$0 { tokenProblem = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(tokenProblem ?? "")
        }
    }

    // MARK: - Status

    @ViewBuilder
    private var status: some View {
        switch connector.state {
        case .off:
            Text("Off").foregroundStyle(.secondary)
        case .listening:
            StatusBadge(String(localized: "On, waiting for Grok"), systemImage: "circle.fill", tint: theme.tint)
        case .failed(let failure):
            Text(Self.words(for: failure)).foregroundStyle(Color.attention)
        }
    }

    static func words(for failure: ConnectorServer.Failure) -> String {
        switch failure {
        case .portInUse(let port):
            String(localized: "Port \(String(port)) is in use. Is another copy of NorthTrace running?")
        case .tokenUnavailable(let status):
            String(localized: "The token couldn’t be read from the Keychain (error \(String(status))).")
        case .other(let message):
            message
        }
    }

    // MARK: - Setup

    private func setupRow(_ client: ConnectorSetup.Client, title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: Spacing.xs / 2) {
                Text(title)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button(copied == client ? "Copied" : "Copy Setup") { copy(client) }
                .help("Copies a Terminal command that includes your token")
        }
    }

    private func copy(_ client: ConnectorSetup.Client) {
        do {
            // The setup carries the token, so it's copied, never shown or logged.
            let setup = try connector.setupCommand(for: client)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(setup, forType: .string)
            copied = client
        } catch {
            tokenProblem = error.localizedDescription
        }
    }

    private func makeNewToken() {
        do {
            try connector.regenerateToken()
            copied = nil
        } catch {
            tokenProblem = error.localizedDescription
        }
    }
}

/// One thing Grok did, or the connector refused, with how long ago.
private struct ConnectorActivityRow: View {
    let item: ConnectorServer.Activity

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Image(systemName: isProblem ? "exclamationmark.triangle" : "checkmark.circle")
                .foregroundStyle(isProblem ? Color.attention : Color.secondary)
                .accessibilityLabel(isProblem ? Text("Problem") : Text("Done"))
            Text(summary)
                .lineLimit(2)
            Spacer()
            Text(item.date, style: .relative)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var isProblem: Bool {
        switch item.event {
        case .connected, .toolSucceeded, .tokenReplaced: false
        case .toolFailed, .unknownTool, .refusedToken, .refusedOrigin: true
        }
    }

    /// Tool names stay as the server records them (`create_issue`).
    private var summary: String {
        switch item.event {
        case .connected(let client): String(localized: "\(client) connected")
        case .toolSucceeded(let tool): tool
        case .toolFailed(let tool, let message): String(localized: "\(tool) didn’t work: \(message)")
        case .unknownTool(let tool): String(localized: "Grok asked for a tool NorthTrace doesn’t have: \(tool)")
        case .refusedToken: String(localized: "Refused a request with a wrong or missing token")
        case .refusedOrigin: String(localized: "Refused a request from a web page or another address")
        case .tokenReplaced: String(localized: "Made a new token")
        }
    }
}
