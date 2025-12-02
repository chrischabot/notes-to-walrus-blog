# CLAUDE.md - Agent Instructions for Notes Publisher

## Project Overview

Notes Publisher is a macOS app that publishes Apple Notes to Walrus Sites. Users sign in with Apple to get a Sui wallet via Enoki zkLogin, then publish their notes as a static blog on decentralized storage.

**Key Constraint:** macOS-only because Apple Notes has no public API on iOS.

**Key Design Decision:** No Sui CLI dependency. The app bundles Node.js and uses HTTP APIs + @mysten/sui SDK for all blockchain operations. CLI tools (sui, walrus, site-builder) cannot work with zkLogin wallets.

## Tech Stack

- **Notes Publisher**: SwiftUI macOS app
  - AppleScript bridge for Apple Notes access
  - Enoki zkLogin with Apple Sign-In (no seed phrases, no extensions)
  - Local HTML generation with iCloud Notes CSS
  - Customizable templates in Application Support
- **Wallet**: Enoki zkLogin (not passkey, not Sui CLI)
- **Storage**: Walrus Sites via HTTP APIs
- **Transaction Building**: Node.js + @mysten/sui SDK (bundled)
- **Network**: Configurable testnet/mainnet

## Current Implementation Status

### Working
- Enoki zkLogin with Apple Sign-In
- Session persistence in Keychain
- Apple Notes reading via AppleScript
- HTML generation with iCloud Notes styling
- Local HTML preview (Generate HTML Only)
- Network switching (testnet/mainnet)
- SUI/WAL balance display
- Customizable templates
- Walrus blob storage via HTTP API
- zkLogin transaction signing via Node.js bridge
- Site publishing infrastructure

### Pending UI Integration
- Connect publishing UI to SitePublisherService
- Progress feedback during publishing
- Site URL display after publish

## Architecture

```
┌─────────────────────────────────────────────────────────┐
│                    Notes Publisher                       │
├─────────────────────────────────────────────────────────┤
│  ┌─────────────────┐  ┌──────────────────────────────┐ │
│  │  EnokiService   │  │  MacNotesService             │ │
│  │  (zkLogin)      │  │  (AppleScript)               │ │
│  └────────┬────────┘  └──────────────┬───────────────┘ │
│           │                          │                  │
│           v                          v                  │
│  ┌─────────────────────────────────────────────────────┐│
│  │                 HTMLGenerator                       ││
│  │  (Templates from AppDirectories)                   ││
│  └─────────────────────┬───────────────────────────────┘│
│                        │                                │
│                        v                                │
│  ┌─────────────────────────────────────────────────────┐│
│  │              SitePublisherService                   ││
│  │  (Orchestrates blob storage + transactions)        ││
│  └──────┬──────────────────┬──────────────────┬───────┘│
│         │                  │                  │        │
│         v                  v                  v        │
│  ┌────────────┐    ┌─────────────┐    ┌────────────┐  │
│  │ WalrusPublisher │ SuiBridge    │    │ EnokiService│  │
│  │ (HTTP API)  │    │ (Node.js)   │    │ (zkProof)  │  │
│  └────────────┘    └─────────────┘    └────────────┘  │
└────────────────────────│────────────────────────────────┘
                         v
              ┌─────────────────────┐
              │    Walrus Sites     │
              │  (Sui blockchain)   │
              └─────────────────────┘
```

### Publishing Pipeline

1. **WalrusPublisherService** - Stores blobs via HTTP PUT to Walrus Publisher API
2. **SuiBridgeService** - Calls Node.js script for transaction building
3. **SitePublisherService** - Orchestrates the complete flow:
   - Store files as blobs → Get zkProof → Build tx → Sign → Execute

## Key Technical Details

### Enoki zkLogin Flow

1. Generate ephemeral Ed25519 keypair with `0x00` scheme flag prefix
2. Request nonce from Enoki API
3. Trigger Apple Sign-In with nonce
4. Send JWT to Enoki to get Sui address
5. Store session in Keychain

Key file: `Shared/Services/Auth/EnokiService.swift`

**Critical**: The ephemeral public key MUST have a `0x00` prefix for Ed25519:
```swift
var prefixedPublicKey = Data([0x00])
prefixedPublicKey.append(publicKey.rawRepresentation)
```

### Network Configuration

Networks are defined in `SuiNetwork` enum (in `AppSettings.swift`):
- `localnet` - For local development (falls back to testnet for Enoki)
- `testnet` - Default, uses testnet APIs
- `mainnet` - Production

Each network has its own:
- RPC URL
- GraphQL URL
- Walrus Publisher/Aggregator URLs
- WAL token type
- Faucet URL (testnet only)

When network changes, user is signed out (zkLogin addresses are network-specific).

### Sui Data Access APIs

Sui offers two primary APIs for data access. **JSON-RPC is deprecated** (April 2026), so use GraphQL or gRPC.

**GraphQL** (recommended for most use cases):
- Docs: https://docs.sui.io/concepts/data-access/graphql-indexer
- Endpoints:
  - Testnet: `https://graphql.testnet.sui.io/graphql`
  - Mainnet: `https://graphql.mainnet.sui.io/graphql`
- Use for: Balances, transaction history, object queries, filtered data
- Advantages: Flexible queries, structured output, historical access (30-90 days)
- Status: Beta, production-ready

**gRPC** (for streaming and high-performance needs):
- Docs: https://docs.sui.io/concepts/data-access/grpc-overview
- Use for: Real-time streaming, indexers, low-latency requirements
- Advantages: Protocol Buffers efficiency, server-side streaming, type-safe
- Limitations: Historical data may be pruned, requires field masks for optimal performance

**When to use which:**
| Use Case | API |
|----------|-----|
| Balance queries | GraphQL |
| Transaction history | GraphQL |
| Object inspection | GraphQL |
| Real-time updates | gRPC (SubscriptionService) |
| High-throughput indexers | gRPC |
| Transaction execution | GraphQL (executeTransactionBlock mutation) |

This app uses GraphQL for all Sui operations via `SuiService.swift`.

### HTML Generation

Static HTML is generated in `HTMLGenerator.swift`:
- Uses templates from `AppDirectories.shared.templatesDirectory`
- Falls back to embedded `DefaultTemplates` if no custom templates
- Outputs to `AppDirectories.shared.outputDirectory`
- Supports light/dark mode via CSS

Template placeholders:
- `{{TITLE}}` - Blog/note title
- `{{CONTENT}}` - Note HTML content
- `{{AUTHOR}}` - Blog author
- `{{NOTES_LIST}}` - Index page note list
- `{{DATE}}` - Note date
- `{{STYLES}}` - CSS content

### Why Xcode, Not SPM

Sign in with Apple requires:
- Properly signed `.app` bundle
- Developer certificate
- `com.apple.developer.applesignin` entitlement

`swift build` creates unsigned executables that fail with `ASAuthorizationError 1000`.

**xcodegen caveat**: Running `xcodegen generate` clears the entitlements file. Always restore `macOS/NotesPublisher.entitlements` after regenerating.

## Key Files

### Core Services

| File | Purpose |
|------|---------|
| `Shared/Services/Auth/EnokiService.swift` | Enoki zkLogin API + session data for signing |
| `Shared/Services/Auth/KeychainHelper.swift` | Session persistence |
| `Shared/Services/NotesService/MacNotesService.swift` | AppleScript bridge |
| `Shared/Services/Publishing/HTMLGenerator.swift` | Static HTML generation |
| `Shared/Services/Publishing/AppDirectories.swift` | Template/output folders |
| `Shared/Services/Publishing/WalrusPublisherService.swift` | HTTP blob storage to Walrus |
| `Shared/Services/Publishing/SuiBridgeService.swift` | Node.js bridge for transactions |
| `Shared/Services/Publishing/SitePublisherService.swift` | Site publishing orchestrator |
| `Shared/Services/Publishing/PublishingCoordinator.swift` | Legacy publish flow |
| `Shared/Services/SuiService/SuiService.swift` | Sui RPC/GraphQL queries |
| `Shared/Services/CLI/CLIBinaryResolver.swift` | Node.js path resolution |

### Node.js Bridge

| File | Purpose |
|------|---------|
| `Resources/CLI/scripts/sui-bridge.js` | Transaction building and zkLogin signing |
| `Resources/CLI/scripts/package.json` | @mysten/sui SDK dependency |
| `Resources/CLI/config/networks.json` | Network configuration |

### Bundled Node.js

The app bundles Node.js for Sui transaction building and the Walrus Sites SDK:

| Path | Purpose |
|------|---------|
| `Resources/CLI/node/{arm64\|x86_64}/bin/` | Bundled Node.js binaries (node, npm, npx) |
| `Resources/CLI/scripts/walrus-sites-sdk/` | Walrus Sites SDK (TypeScript) |
| `Resources/CLI/scripts/sui-bridge.js` | zkLogin transaction signing |
| `Shared/Services/CLI/CLIBinaryResolver.swift` | Resolves bundled binary paths |
| `Shared/Services/CLI/NodeService.swift` | Node.js/npm command execution |
| `Shared/Services/CLI/CLIExecutor.swift` | Process execution wrapper |
| `Shared/Models/CLITool.swift` | CLI tool enum (node, npm, npx) |

**Architecture Detection:**
```swift
// CLIArchitecture.current automatically detects arm64 vs x86_64
let nodePath = CLIBinaryResolver.shared.binaryPath(for: .node)
```

**Environment Setup:**
```swift
// nodeEnvironment() provides proper PATH, NODE_PATH, npm_config_prefix
let env = CLIBinaryResolver.shared.nodeEnvironment()
```

### Models

| File | Purpose |
|------|---------|
| `Shared/Models/AppSettings.swift` | User settings, SuiNetwork enum |
| `Shared/Models/PublishingState.swift` | Publishing flow states |
| `Shared/Models/Note.swift` | Note data model |
| `Shared/Models/CLITool.swift` | CLI tool enum (Node.js only) |

### Views

| File | Purpose |
|------|---------|
| `Shared/Views/Dashboard/DashboardView.swift` | Main view |
| `Shared/Views/Settings/SettingsView.swift` | Settings sheet |
| `Shared/ViewModels/DashboardViewModel.swift` | Main state management |

### Configuration

| File | Purpose |
|------|---------|
| `project.yml` | xcodegen configuration |
| `macOS/NotesPublisher.entitlements` | Sign in with Apple entitlement |
| `macOS/Info.plist` | App metadata |

## Design Documentation

- **[app-design.md](app-design.md)** - macOS SwiftUI app specs (HIG, colors, layout, interactions)
- **[html-design.md](html-design.md)** - Generated blog HTML/CSS specs (iCloud Notes styling)

## Commands

```bash
# Generate Xcode project
xcodegen generate

# Restore entitlements (xcodegen clears them)
cat > macOS/NotesPublisher.entitlements << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.developer.applesignin</key>
    <array>
        <string>Default</string>
    </array>
    <key>com.apple.security.app-sandbox</key>
    <false/>
    <key>keychain-access-groups</key>
    <array>
        <string>$(AppIdentifierPrefix)com.chrischabot.notespublisher</string>
    </array>
</dict>
</plist>
EOF

# Open in Xcode
open NotesPublisher.xcodeproj

# View debug logs
log stream --predicate 'subsystem == "com.walrus.notes-publisher"' --level debug

# Build from command line (no signing)
xcodebuild -project NotesPublisher.xcodeproj -scheme NotesPublisher build CODE_SIGNING_ALLOWED=NO
```

## Important Constraints

1. **macOS only** - Apple Notes has no public API on iOS
2. **No Sui CLI** - App must work without any CLI tools installed
3. **Enoki only** - No passkey auth, use zkLogin with Apple Sign-In
4. **Xcode required** - SPM builds can't use Sign in with Apple
5. **xcodegen clears entitlements** - Always restore after regenerating
6. **zkLogin addresses are network-specific** - Sign out when network changes

## Why No CLI Tools

CLI tools (`sui`, `walrus`, `site-builder`) cannot work with zkLogin:
- They expect traditional private keys in `~/.sui/sui_config/`
- zkLogin provides ephemeral keypairs + zkProof, not exportable keys
- No CLI has native zkLogin support

**Solution**: Use Node.js + @mysten/sui SDK which has full zkLogin signing support via `getZkLoginSignature()`.

## Enoki Configuration

- API Key: `enoki_public_3b4463da85435b57c210aa7d5039dadf`
- Bundle ID: `com.chrischabot.notespublisher`
- Services ID: `com.mystenlabs.walrus.to.blog`
- Callback URL: `https://api.enoki.mystenlabs.com/v1/zklogin/callback/apple`

## Walrus Sites Package IDs

| Network | Package ID |
|---------|-----------|
| Testnet | `0xf99aee9f21493e1590e7e5a9aea6f343a1f381031a04a732724871fc294be799` |
| Mainnet | `0x26eb7ee8688da02c5f671679524e379f0b837a12f1d1d799f255b7eea260ad27` |

## Next Steps to Complete

1. **UI Integration**: Connect SitePublisherService to publish button
2. **Progress Feedback**: Show upload/transaction progress
3. **Site Updates**: Track site object ID, support updating existing sites
4. **Error Handling**: Better user feedback for publishing failures
