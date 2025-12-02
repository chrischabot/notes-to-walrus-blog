# Notes Publisher - Development Plan

This document tracks the development status of Notes Publisher and outlines remaining work.

---

## Overview

Notes Publisher is a macOS app that publishes Apple Notes to Walrus Sites. The app uses:
- **Enoki zkLogin** with Apple Sign-In for wallet management (no CLI, no seed phrases)
- **AppleScript** to read notes from Apple Notes
- **HTMLGenerator** to create static sites with iCloud Notes styling
- **Walrus Sites** for decentralized hosting

---

## Current Status

### Completed Features

#### Phase 1: Core App Structure
- [x] SwiftUI macOS app architecture
- [x] Xcode project with proper signing
- [x] Theme system (colors, typography, spacing)
- [x] AppSettings with UserDefaults persistence
- [x] DashboardView main interface
- [x] SettingsView with all configuration options

#### Phase 2: Authentication (Enoki zkLogin)
- [x] EnokiService with full zkLogin flow
- [x] Ephemeral keypair generation (Ed25519 with 0x00 prefix)
- [x] Nonce request from Enoki API
- [x] Apple Sign-In integration (ASAuthorizationController)
- [x] JWT to Enoki for address derivation
- [x] Session persistence in Keychain
- [x] Session restoration on app launch
- [x] Sign out functionality
- [x] Network switching (signs out user, reconfigures Enoki)

#### Phase 3: Apple Notes Integration
- [x] MacNotesService with AppleScript bridge
- [x] Folder listing from Apple Notes
- [x] Note reading with HTML content
- [x] Note model (id, title, body, modificationDate)
- [x] Folder selection UI

#### Phase 4: HTML Generation
- [x] HTMLGenerator service
- [x] Index page with note list
- [x] Individual note pages
- [x] iCloud Notes CSS styling
- [x] Light/dark mode support
- [x] Responsive design
- [x] Template system with placeholders
- [x] AppDirectories for template/output management
- [x] Custom templates in ~/Library/Application Support
- [x] Default embedded templates
- [x] "Generate HTML Only" button for local preview
- [x] "Open Templates" and "Open Output" buttons in settings

#### Phase 5: Network Configuration
- [x] SuiNetwork enum (localnet, testnet, mainnet)
- [x] Network-specific URLs (RPC, GraphQL, Walrus)
- [x] WAL token type per network
- [x] Faucet URL (testnet only)
- [x] Network picker in settings
- [x] EnokiService network configuration
- [x] User sign-out on network change

#### Phase 6: Balance Display
- [x] SuiService for GraphQL queries
- [x] SUI balance fetching
- [x] WAL token balance fetching
- [x] Balance display in UI
- [x] Minimum balance checks (0.01 SUI, 0.1 WAL)
- [x] "Get Test SUI" and "Get WAL" buttons

---

### Completed Work

#### Phase 7: Transaction Signing with zkLogin ✓

Publishing to Walrus Sites requires signing transactions with zkLogin proofs. **No CLI tools** - we use bundled Node.js with the @mysten/sui SDK.

**Why No CLI Tools:**
- `sui`, `walrus`, and `site-builder` CLIs expect traditional private keys in `~/.sui/sui_config/`
- zkLogin provides ephemeral keypairs + zkProof, not traditional keys
- CLIs have no native zkLogin support
- Solution: Use Node.js SDK which has full zkLogin signing support

**7.1 zkProof Generation** ✓
- [x] Call `getZkProof()` from EnokiService
- [x] Store maxEpoch and randomness from nonce response
- [x] Provide session data via `getSessionData()` method

**7.2 Transaction Building** ✓
- [x] Build Sui transaction bytes via Node.js bridge (`sui-bridge.js`)
- [x] Use @mysten/sui SDK Transaction class
- [x] Support create site and update site transactions

**7.3 zkLogin Signature Assembly** ✓
- [x] Sign transaction with ephemeral private key
- [x] Combine with zkProof using `getZkLoginSignature()`
- [x] Assembly: ephemeralPrivateKey + zkProof + maxEpoch + userSalt + JWT

**7.4 Transaction Execution** ✓
- [x] Submit signed transaction to Sui RPC
- [x] Handle transaction results and created objects

**Key Files Created:**
- `Resources/CLI/scripts/sui-bridge.js` - Node.js transaction bridge
- `Shared/Services/Publishing/SuiBridgeService.swift` - Swift wrapper for Node.js bridge

---

#### Phase 8: Walrus Publishing ✓

**No CLI dependency** - uses HTTP APIs and Node.js SDK.

**Package IDs:**
| Network | Package ID |
|---------|-----------|
| Testnet | `0xf99aee9f21493e1590e7e5a9aea6f343a1f381031a04a732724871fc294be799` |
| Mainnet | `0x26eb7ee8688da02c5f671679524e379f0b837a12f1d1d799f255b7eea260ad27` |

**8.1 Walrus HTTP API Integration** ✓
- [x] Store blobs via HTTP PUT to `/v1/blobs?epochs=N`
- [x] Handle newlyCreated and alreadyCertified responses
- [x] Concurrent blob uploads for performance

**8.2 Node.js Transaction Bridge** ✓
- [x] `build-site-tx` - Create new site transaction
- [x] `build-update-tx` - Update existing site transaction
- [x] `sign-tx` - Sign with zkLogin credentials
- [x] `execute-tx` - Execute signed transaction
- [x] `get-epoch` - Get current Sui epoch

**8.3 Publishing Flow** ✓
1. Store all site files as Walrus blobs (HTTP API)
2. Get zkProof from Enoki
3. Build site transaction (Node.js bridge)
4. Sign transaction with zkLogin (Node.js bridge)
5. Execute transaction (Node.js bridge)
6. Return site URL

**Key Files Created:**
- `Shared/Services/Publishing/WalrusPublisherService.swift` - HTTP blob storage
- `Shared/Services/Publishing/SuiBridgeService.swift` - Node.js bridge caller
- `Shared/Services/Publishing/SitePublisherService.swift` - Publishing orchestrator

**Site URL Format:**
- Testnet: `https://{object_id}.walrus.site`
- Mainnet: `https://{object_id}.wal.app`

**Reference:** [Walrus Sites Docs](https://docs.wal.app/walrus-sites/)

---

#### Phase 9: Publishing UI Polish

**9.1 Progress Feedback**
- [ ] Show upload progress for each file
- [ ] Display blob IDs as they complete
- [ ] Show transaction status

**9.2 Success State**
- [ ] Display final site URL
- [ ] "Open in Browser" button
- [ ] Copy URL to clipboard

**9.3 Error Handling**
- [ ] User-friendly error messages
- [ ] Retry option for failed uploads
- [ ] Network connectivity detection

---

#### Phase 10: Optional Enhancements

**10.1 Site History**
- [ ] Track published sites (URL, date, note count)
- [ ] List previous publications
- [ ] Re-publish or update options

**10.2 Media Support**
- [ ] Extract images from Apple Notes
- [ ] Upload images to Walrus
- [ ] Update HTML with blob URLs

**10.3 SuiNS Integration**
- [ ] Custom domain support (blogname.wal.app)
- [ ] Domain registration flow
- [ ] Link domain to site

---

## File Structure

```
notes-blog/
├── Package.swift
├── project.yml                          # xcodegen config
├── NotesPublisher.xcodeproj             # Generated Xcode project
│
├── Shared/
│   ├── App/
│   │   └── NotesPublisherApp.swift      # App entry point
│   │
│   ├── Models/
│   │   ├── AppSettings.swift            # Settings + SuiNetwork enum
│   │   ├── Note.swift                   # Note data model
│   │   ├── NoteFolder.swift             # Folder model
│   │   ├── PublishingState.swift        # Publishing flow states
│   │   ├── PublishingError.swift        # Error types
│   │   └── CLITool.swift                # CLI tool enum (Node.js only)
│   │
│   ├── ViewModels/
│   │   └── DashboardViewModel.swift     # Main state management
│   │
│   ├── Views/
│   │   ├── Dashboard/
│   │   │   └── DashboardView.swift      # Main view
│   │   ├── Settings/
│   │   │   └── SettingsView.swift       # Settings sheet
│   │   └── Components/
│   │       ├── BalanceCardView.swift    # Wallet balance card
│   │       ├── FolderPickerView.swift   # Folder selection
│   │       ├── PublishButtonView.swift  # Publish button + progress
│   │       └── StatCardView.swift       # Stats display
│   │
│   ├── Services/
│   │   ├── Auth/
│   │   │   ├── EnokiService.swift       # Enoki zkLogin + session data
│   │   │   └── KeychainHelper.swift     # Keychain storage
│   │   │
│   │   ├── NotesService/
│   │   │   └── MacNotesService.swift    # AppleScript bridge
│   │   │
│   │   ├── CLI/
│   │   │   └── CLIBinaryResolver.swift  # Node.js path resolution
│   │   │
│   │   ├── Publishing/
│   │   │   ├── HTMLGenerator.swift      # Static HTML generation
│   │   │   ├── AppDirectories.swift     # Template/output folders
│   │   │   ├── PublishingCoordinator.swift # Publish orchestration
│   │   │   ├── WalrusPublisherService.swift # HTTP blob storage
│   │   │   ├── SuiBridgeService.swift   # Node.js bridge caller
│   │   │   └── SitePublisherService.swift # Site publishing orchestrator
│   │   │
│   │   └── SuiService/
│   │       └── SuiService.swift         # Sui RPC/GraphQL
│   │
│   └── Design/
│       └── Theme.swift                  # Colors, typography, spacing
│
├── macOS/
│   ├── NotesPublisher.entitlements      # Sign in with Apple + Keychain
│   └── Info.plist                       # App metadata
│
├── Resources/
│   └── CLI/
│       ├── node/                        # Bundled Node.js (arm64, x86_64)
│       │   ├── arm64/bin/node
│       │   └── x86_64/bin/node
│       ├── scripts/
│       │   ├── sui-bridge.js            # Transaction building/signing
│       │   ├── package.json             # @mysten/sui dependency
│       │   └── node_modules/            # Installed dependencies
│       └── config/
│           └── networks.json            # Network configuration
│
└── Documentation/
    ├── README.md                        # User guide
    ├── CLAUDE.md                        # Agent instructions
    ├── DEVELOPMENT_PLAN.md              # This file
    └── blog.md                          # Sign in with Apple guide
```

---

## Quick Commands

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

# Build from command line (no code signing)
xcodebuild -project NotesPublisher.xcodeproj -scheme NotesPublisher build CODE_SIGNING_ALLOWED=NO
```

---

## Testing Checklist

### Prerequisites
- [ ] Apple Developer account configured
- [ ] Enoki project with Apple auth provider
- [ ] Bundle ID added to Enoki allowed client IDs
- [ ] "Blog" folder in Apple Notes with test notes

### Authentication
- [ ] Sign in with Apple works
- [ ] Wallet address displayed
- [ ] Session persists across app restart
- [ ] Sign out clears session
- [ ] Network switch signs out user

### Notes Reading
- [ ] Folder list populated
- [ ] Notes count shown
- [ ] Notes content readable

### HTML Generation
- [ ] "Generate HTML Only" creates files
- [ ] Output folder opens in Finder
- [ ] Templates folder opens in Finder
- [ ] Custom templates are applied
- [ ] Light/dark mode CSS works

### Publishing (Once Implemented)
- [ ] Transaction signed successfully
- [ ] Files uploaded to Walrus
- [ ] Site URL returned
- [ ] Site accessible in browser

---

## Resources

- [Enoki Documentation](https://docs.enoki.mystenlabs.com/)
- [Sui zkLogin](https://docs.sui.io/concepts/cryptography/zklogin)
- [Walrus Sites](https://docs.wal.app/walrus-sites/)
- [Sui GraphQL](https://docs.sui.io/references/sui-graphql)
- [ASAuthorizationController](https://developer.apple.com/documentation/authenticationservices/asauthorizationcontroller)
