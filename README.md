# NorthTrace

NorthTrace is a notes, tasks, and development-planning app for Mac, iPhone, and iPad. The Mac is where you do most of the work; the iPhone and iPad apps let you read, search, capture ideas, and manage today's tasks. Everything syncs through your private iCloud database.

This repository is the source of truth for NorthTrace.

## Features

- **Notes:** rich-text and Markdown notes with pictures, links, checklists, and tags, organized into folders and projects.
- **Tasks:** daily notes, a Today view, due dates, and an inbox for quick captures.
- **Development planning:** an optional module for build plans, phases, issues, decisions, technical debt, releases, and the rules a coding agent should follow.
- **Apple integrations:** optional Reminders and Calendar sync on the Mac, Spotlight search, Siri, and Shortcuts.
- **Coding agent connector:** an optional Mac-only MCP server, bound to localhost and protected by a token stored in the Keychain, that lets a coding agent read and update plans, issues, releases, and notes.
- **No third-party dependencies:** the apps use Apple frameworks only and contain no tracking or analytics.

## Requirements

| Platform | Requirement |
| --- | --- |
| Mac | macOS 26 or later |
| iPhone and iPad | iOS 26 or iPadOS 26 or later |
| Development | Xcode 27 on a Mac |

The code uses Swift 6 language mode and Swift tools 6.2 or later.

## Architecture

| Path | Contents |
| --- | --- |
| `north_trace/` | The Mac app (`north_trace` target), built with SwiftUI and AppKit |
| `north_trace_iOS/` | The iPhone and iPad app (`north_trace_iOS` target), built with SwiftUI and UIKit |
| `Packages/Design/` | Themes, colors, typography, shared components, and logging |
| `Packages/Core/` | SwiftData models, persistence, CloudKit sync, and domain rules; depends on Design |
| `Packages/Editor/` | Note storage, the TextKit 2 editor for Mac, and reading views for iPhone and iPad; depends on Design |
| `Packages/Connector/` | The local MCP connector used by the Mac app; depends on Core, Design, and Editor |
| `north_traceTests/`, `north_traceUITests/` | Mac app unit tests and UI tests |

Shared code lives in the local Swift packages. `NorthTraceStore` in Core owns the single SwiftData container, which is stored in an App Group and synced through CloudKit. Package tests use Swift Testing and never open the real store.

## Building

```bash
git clone https://github.com/Joe-dev574/north_trace.git
cd north_trace
open north_trace.xcodeproj
```

In Xcode, select the `north_trace` scheme for Mac or `north_trace_iOS` for iPhone and iPad, then run it. If you are building your own fork, configure signing first as described below.

To build and test the packages from the command line:

```bash
for package in Design Core Editor Connector; do
  swift build --package-path "Packages/$package"
  swift test --package-path "Packages/$package"
done
```

The packages build without an Apple developer account.

## Signing and iCloud for forks

The checked-in project uses the maintainer's bundle identifier, team, iCloud container, and App Group. To sign and run your own copy:

1. In Xcode, open **Signing & Capabilities** for each target. Select your own team and change the bundle identifier from `com.tnt.northTrace` to one you own. Use the same identifier for `north_trace` and `north_trace_iOS`, and give the test targets matching suffixes.
2. Enable **iCloud** with CloudKit, **App Groups**, and **Push Notifications** for both app targets, using your own iCloud container and App Group.
3. Replace the corresponding identifiers in both entitlements files:
   - `north_trace/north_trace.entitlements`
   - `north_trace_iOS/north_trace_iOS.entitlements`
4. Update `cloudKitContainerID` and `appGroupID` in `Packages/Core/Sources/Core/Persistence/NorthTraceStore.swift`.
5. Search the repository for the remaining identifiers and update anything else your fork needs, such as the exported drag type in `north-trace-Info.plist`, the connector's Keychain service, and the Premium in-app purchase identifier `com.tnt.northTrace.premium` in `Packages/Core/Sources/Core/Premium/PremiumAccess.swift`.

```bash
git grep -n -i 'tnt'
```

The App Group is required because it holds the database. iCloud sync is optional at runtime; without iCloud, the app keeps working with local data. If you distribute your fork, create your own StoreKit products in App Store Connect.

## Contributing

Read [CONTRIBUTING.md](CONTRIBUTING.md) and [AGENTS.md](AGENTS.md) before opening a pull request. Everyone participating is expected to follow the [Code of Conduct](CODE_OF_CONDUCT.md). Report security vulnerabilities privately as described in [SECURITY.md](SECURITY.md).

## License

Copyright (C) 2026 Joseph DeWeese

NorthTrace is free software, licensed under the [GNU General Public License v3.0](LICENSE). You can use, study, modify, and distribute it under those terms. If you distribute a modified version, you must make its source code available under the same license.

The NorthTrace name and app icon identify the official app. Distributed forks should use their own name and icon so users can tell them apart from the official version.
