# Walrus Sites SDK

A full-parity TypeScript implementation for publishing and serving Walrus Sites on the Sui blockchain. This SDK provides both a CLI interface for Swift interop and a programmatic API for Node.js applications.

## Table of Contents

- [Overview](#overview)
- [Architecture](#architecture)
- [Installation](#installation)
- [CLI Reference](#cli-reference)
- [TypeScript API](#typescript-api)
- [Swift Bridge](#swift-bridge)
- [Technical Details](#technical-details)
- [Configuration](#configuration)
- [Examples](#examples)
- [Testing](#testing)

---

## Overview

The Walrus Sites SDK enables publishing static websites to decentralized storage using Walrus and the Sui blockchain. It provides:

- **Publisher SDK**: Create, update, and destroy Walrus Sites
- **Portal SDK**: Resolve domains and fetch site resources
- **CLI Interface**: JSON stdin/stdout for cross-language integration
- **Swift Bridge**: Native macOS integration for Notes Publisher

### Key Features

- Full CLI parity with the official `walrus-sites` Rust CLI
- Quilt packing for efficient blob storage (groups small files)
- Little-endian SHA256 hashing for integrity verification
- Base36 object ID encoding for URL-friendly subdomains
- PTB (Programmable Transaction Block) batching for large sites
- Support for `ws-resources.json` configuration
- Route pattern matching for SPA and dynamic routing
- Blocklist/allowlist support for portal operations

---

## Architecture

```
┌─────────────────────────────────────────────────────────────────────┐
│                         Notes Publisher (macOS)                      │
├─────────────────────────────────────────────────────────────────────┤
│                      SitePublisherServiceV2                          │
│                              │                                       │
│              ┌───────────────┴───────────────┐                      │
│              ▼                               ▼                      │
│   WalrusSitesSDKBridge                SuiBridgeService              │
│   (TypeScript SDK)                    (zkLogin Signing)             │
├─────────────────────────────────────────────────────────────────────┤
│                         Node.js Runtime                              │
│              ┌───────────────┴───────────────┐                      │
│              ▼                               ▼                      │
│      walrus-sites-sdk                  sui-bridge.js                │
│   ┌──────────────────┐              ┌──────────────────┐            │
│   │ • Indexing       │              │ • zkLogin Sign   │            │
│   │ • Blob Storage   │              │ • Tx Execution   │            │
│   │ • Tx Building    │              │                  │            │
│   │ • Portal Ops     │              │                  │            │
│   └──────────────────┘              └──────────────────┘            │
├─────────────────────────────────────────────────────────────────────┤
│                              Network                                 │
│              ┌───────────────┴───────────────┐                      │
│              ▼                               ▼                      │
│     Walrus Publisher/Aggregator         Sui Blockchain              │
│     (Blob Storage)                      (Site Objects)              │
└─────────────────────────────────────────────────────────────────────┘
```

### Component Responsibilities

| Component | Responsibility |
|-----------|----------------|
| `walrus-sites-sdk` | Site indexing, blob storage, transaction building, portal operations |
| `sui-bridge.js` | zkLogin signature generation, transaction execution |
| `WalrusSitesSDKBridge` | Swift ↔ TypeScript SDK bridge |
| `SuiBridgeService` | Swift ↔ zkLogin bridge |
| `SitePublisherServiceV2` | Orchestrates the complete publishing flow |

---

## Installation

### Prerequisites

- Node.js 18+ (bundled with Notes Publisher)
- npm or pnpm

### Build from Source

```bash
cd Resources/CLI/scripts/walrus-sites-sdk

# Install dependencies
npm install

# Build TypeScript
npm run build

# Run tests
npm test
```

### Directory Structure

```
walrus-sites-sdk/
├── src/
│   ├── index.ts              # Main entry point & exports
│   ├── cli.ts                # CLI command dispatcher
│   ├── types/                # TypeScript type definitions
│   │   ├── index.ts          # Type re-exports
│   │   ├── network.ts        # Network configuration types
│   │   ├── resources.ts      # Resource descriptor types
│   │   ├── portal.ts         # Portal operation types
│   │   ├── publishing.ts     # Publishing option types
│   │   └── wallet.ts         # Wallet/zkLogin types
│   ├── utils/                # Utility functions
│   │   ├── base36.ts         # Base36 encoding/decoding
│   │   ├── base64.ts         # Base64url utilities
│   │   └── hash.ts           # SHA256 hashing (little-endian)
│   ├── walrus/               # Walrus HTTP client
│   │   └── WalrusClient.ts   # Blob storage operations
│   ├── publisher/            # Publisher SDK
│   │   ├── content-types.ts  # MIME type detection
│   │   ├── ws-resources.ts   # Config file loader
│   │   ├── resource-index.ts # Directory scanner
│   │   ├── quilt.ts          # Quilt packing algorithm
│   │   └── publisher-sdk.ts  # High-level API
│   ├── portal/               # Portal SDK
│   │   └── portal-sdk.ts     # Domain resolution & fetching
│   └── sui/                  # Sui transaction building
│       └── transaction-builder.ts
├── dist/                     # Compiled JavaScript
├── package.json
├── tsconfig.json
└── vitest.config.ts
```

---

## CLI Reference

The CLI uses JSON for both input and output, making it ideal for cross-language integration.

### Usage

```bash
node dist/index.js <command> --params '<json>'
```

Or via stdin:

```bash
echo '{"dir": "/path/to/site"}' | node dist/index.js build-index
```

### Response Format

All commands return JSON with this structure:

```json
{
  "success": true,
  "data": { ... }
}
```

Or on error:

```json
{
  "success": false,
  "error": {
    "code": "ERROR_CODE",
    "message": "Human-readable message",
    "stack": "Optional stack trace"
  }
}
```

### Publisher Commands

#### `build-index`

Scan a directory and build resource descriptors with content hashes.

**Input:**
```json
{
  "dir": "/path/to/site",
  "wsResourcesPath": "/path/to/ws-resources.json",  // optional
  "listDirectory": false  // optional, generate index.html for dirs
}
```

**Output:**
```json
{
  "siteName": "my-site",
  "metadata": { "author": "Alice" },
  "objectId": null,
  "resources": [
    {
      "path": "/index.html",
      "fullPath": "/path/to/site/index.html",
      "contentType": "text/html",
      "size": 1234,
      "blobHashLe": "79339277192585432168180610419918007990614523917499127028748645100776430847883"
    }
  ],
  "totalSize": 5678,
  "fileCount": 10
}
```

#### `store-quilts`

Store site resources as quilts (packed blobs) to Walrus.

**Input:**
```json
{
  "dir": "/path/to/site",
  "epochs": 5,
  "permanent": false,
  "skipQuilts": false,
  "network": "testnet"
}
```

**Output:**
```json
{
  "resources": [
    {
      "path": "/index.html",
      "blobIdU256": "12345678901234567890",
      "quiltPatchId": "base64url-encoded-patch-id",
      "blobHashLe": "79339277192585432168180610419918007990614523917499127028748645100776430847883"
    }
  ]
}
```

#### `build-create-tx`

Build a transaction to create a new Walrus Site.

**Input:**
```json
{
  "resources": [
    {
      "path": "/index.html",
      "blobIdU256": "12345678901234567890",
      "blobHashLe": "79339277192585432168180610419918007990614523917499127028748645100776430847883",
      "contentType": "text/html",
      "quiltPatchId": "optional-patch-id"
    }
  ],
  "siteName": "my-site",
  "senderAddress": "0x...",
  "metadata": { "author": "Alice" },
  "gasBudget": "100000000",
  "network": "testnet"
}
```

**Output:**
```json
{
  "transactionBytes": "base64-encoded-transaction",
  "transactionCount": 1
}
```

#### `build-update-tx`

Build transactions to update an existing site.

**Input:**
```json
{
  "siteObjectId": "0x...",
  "resourceOps": [
    { "type": "create", "resource": { ... } },
    { "type": "delete", "path": "/old-file.html" }
  ],
  "routeOps": [
    { "type": "add", "pattern": "/blog/*", "target": "/index.html" }
  ],
  "newMetadata": { "version": "2.0" },
  "newName": "renamed-site",
  "network": "testnet"
}
```

**Output:**
```json
{
  "transactionBytes": ["base64-tx-1", "base64-tx-2"],
  "transactionCount": 2
}
```

#### `build-destroy-tx`

Build a transaction to destroy a site.

**Input:**
```json
{
  "siteObjectId": "0x...",
  "resourcePaths": ["/index.html", "/style.css"],
  "routePatterns": ["/blog/*"],
  "network": "testnet"
}
```

**Output:**
```json
{
  "transactionBytes": "base64-encoded-transaction"
}
```

#### `estimate-cost`

Estimate storage cost without actually storing.

**Input:**
```json
{
  "dir": "/path/to/site",
  "epochs": 5,
  "network": "testnet"
}
```

**Output:**
```json
{
  "fileCount": 10,
  "totalBytes": 12345,
  "estimatedWalCost": "0.0500",
  "transactionCount": 1,
  "epochs": 5
}
```

### Portal Commands

#### `resolve-domain`

Resolve a subdomain to a site object ID.

**Input:**
```json
{
  "subdomain": "mysite",
  "network": "testnet"
}
```

**Output:**
```json
{
  "objectId": "0x...",
  "resolvedFrom": "suins"
}
```

Or for base36:
```json
{
  "objectId": "0x...",
  "resolvedFrom": "b36"
}
```

#### `fetch-routes`

Get routes configured for a site.

**Input:**
```json
{
  "objectId": "0x...",
  "network": "testnet"
}
```

**Output:**
```json
{
  "routes": [
    { "pattern": "/blog/*", "target": "/index.html" },
    { "pattern": "/api/**", "target": "/api/handler.html" }
  ]
}
```

### Utility Commands

#### `convert`

Convert between hex and base36 object IDs.

**Input (hex to base36):**
```json
{
  "hex": "0x0000000000000000000000000000000000000000000000000000000000000001"
}
```

**Output:**
```json
{
  "hex": "0x0000000000000000000000000000000000000000000000000000000000000001",
  "base36": "1"
}
```

**Input (base36 to hex):**
```json
{
  "base36": "67yljf2l7io00bjx3t5l34vbow6z79bgkqvblfxvq0raap1yu1"
}
```

#### `compute-hash`

Compute blob hash for content.

**Input (from file):**
```json
{
  "filePath": "/path/to/file"
}
```

**Input (from base64 content):**
```json
{
  "content": "SGVsbG8gV29ybGQ="
}
```

**Output:**
```json
{
  "hashLe": "79339277192585432168180610419918007990614523917499127028748645100776430847883",
  "hashLeHex": "0xaf5b2e8c..."
}
```

#### `get-site-url`

Get the full URL for a site.

**Input:**
```json
{
  "objectId": "0xf99aee9f21493e1590e7e5a9aea6f343a1f381031a04a732724871fc294be799",
  "network": "testnet"
}
```

**Output:**
```json
{
  "url": "https://67yljf2l7io00bjx3t5l34vbow6z79bgkqvblfxvq0raap1yu1.walrus.site",
  "base36": "67yljf2l7io00bjx3t5l34vbow6z79bgkqvblfxvq0raap1yu1",
  "portalDomain": "walrus.site"
}
```

#### `get-network`

Get network configuration.

**Input:**
```json
{
  "network": "testnet"
}
```

**Output:**
```json
{
  "packageId": "0xf99aee9f21493e1590e7e5a9aea6f343a1f381031a04a732724871fc294be799",
  "rpcUrl": "https://fullnode.testnet.sui.io:443",
  "graphqlUrl": "https://graphql.testnet.sui.io/graphql",
  "publisherUrl": "https://publisher.walrus-testnet.walrus.space",
  "aggregatorUrl": "https://aggregator.walrus-testnet.walrus.space",
  "portalDomain": "walrus.site",
  "b36DomainResolutionSupport": true
}
```

#### `ping`

Test connectivity.

**Output:**
```json
{
  "pong": true,
  "timestamp": 1701234567890
}
```

#### `help`

List available commands.

**Output:**
```json
{
  "commands": ["build-index", "store-quilts", ...],
  "usage": "walrus-sites-sdk <command> --params <json>"
}
```

---

## TypeScript API

### PublisherSDK

High-level API for publishing sites.

```typescript
import { PublisherSDK, NETWORKS } from 'walrus-sites-sdk';

const sdk = new PublisherSDK({
  network: NETWORKS.testnet,
  wallet: myWalletAdapter,
});

// Publish a new site
const result = await sdk.publishSite({
  dir: '/path/to/site',
  siteName: 'my-site',
  epochs: { epochs: 5 },
  network: NETWORKS.testnet,
  wallet: myWalletAdapter,
});

console.log(result.siteUrl); // https://xyz.walrus.site
```

### PortalSDK

Resolve and fetch site resources.

```typescript
import { PortalSDK, NETWORKS } from 'walrus-sites-sdk';

const portal = new PortalSDK({
  network: NETWORKS.testnet,
});

// Resolve a domain
const objectId = await portal.resolveSubdomain('mysite');

// Fetch a resource
const result = await portal.fetchResource(objectId, '/index.html');
console.log(new TextDecoder().decode(result.body));
```

### Utility Functions

```typescript
import {
  objectIdToBase36,
  base36ToObjectId,
  computeBlobHashLe,
  getContentType,
} from 'walrus-sites-sdk';

// Convert object IDs
const b36 = objectIdToBase36('0x...');
const hex = base36ToObjectId(b36);

// Compute blob hash
const hash = computeBlobHashLe(new Uint8Array([1, 2, 3]));

// Get MIME type
const contentType = getContentType('index.html'); // 'text/html'
```

### Resource Indexing

```typescript
import { buildResourceIndex, loadWsResources } from 'walrus-sites-sdk';

// Load configuration
const config = await loadWsResources('/path/to/site');

// Build index
const index = await buildResourceIndex('/path/to/site', {
  config,
  listDirectory: false,
});

console.log(`${index.fileCount} files, ${index.totalSize} bytes`);
```

### Quilt Packing

```typescript
import { QuiltPacker, storeQuilts } from 'walrus-sites-sdk';

// Pack resources into quilts
const packer = new QuiltPacker({ maxQuiltSize: 512 * 1024 * 1024 });
const quilts = packer.packResources(resources);

// Store quilts to Walrus
const stored = await storeQuilts(resources, network, {
  epochs: 5,
  deletable: true,
});
```

### Transaction Building

```typescript
import {
  buildCreateSiteTransaction,
  buildUpdateSiteTransaction,
  MAX_RESOURCES_PER_TX,
} from 'walrus-sites-sdk';

// Build create transaction
const { transactions } = buildCreateSiteTransaction({
  packageId: network.packageId,
  siteName: 'my-site',
  resources: storedResources,
  senderAddress: '0x...',
});

// Sign and execute each transaction
for (const tx of transactions) {
  const signed = await wallet.signTransaction(tx);
  await client.executeTransaction(signed);
}
```

---

## Swift Bridge

### WalrusSitesSDKBridge

The Swift bridge provides async methods that call the CLI.

```swift
import Foundation

let sdk = WalrusSitesSDKBridge()

// Build index
let index = try await sdk.buildIndex(
    directory: siteURL.path,
    listDirectory: false
)

// Store quilts
let stored = try await sdk.storeQuilts(
    directory: siteURL.path,
    epochs: 5,
    permanent: false,
    network: .testnet
)

// Build transaction
let tx = try await sdk.buildCreateTransaction(
    resources: resourcesForTx,
    siteName: "my-site",
    senderAddress: address,
    network: .testnet
)

// Get site URL
let urlResponse = try await sdk.getSiteURL(
    objectId: siteObjectId,
    network: .testnet
)
print(urlResponse.url) // https://xyz.walrus.site
```

### SitePublisherServiceV2

Complete publishing orchestration.

```swift
let publisher = SitePublisherServiceV2()

let result = try await publisher.publishSite(
    directoryURL: siteURL,
    siteName: "my-blog",
    epochs: 5,
    permanent: false,
    network: .testnet,
    enokiService: enokiService,
    progressHandler: { progress in
        switch progress {
        case .indexing:
            print("Indexing files...")
        case .uploading(let current, let total, let bytes):
            print("Uploading \(current)/\(total) files...")
        case .signing(let index, let total):
            print("Signing transaction \(index)/\(total)...")
        case .executing(let index, let total):
            print("Executing transaction \(index)/\(total)...")
        case .complete:
            print("Done!")
        }
    }
)

print("Published: \(result.siteURL)")
```

---

## Technical Details

### Blob Hash (Little-Endian SHA256)

Walrus Sites uses a little-endian representation of the SHA256 hash for blob integrity verification. This is critical for portal compatibility.

```typescript
// The hash is computed as SHA256, then interpreted as a little-endian u256
function computeBlobHashLe(content: Uint8Array): bigint {
  const hash = sha256(content);

  // Interpret as little-endian u256
  let result = 0n;
  for (let i = 0; i < 32; i++) {
    result |= BigInt(hash[i]) << BigInt(i * 8);
  }
  return result;
}
```

### Base36 Object IDs

Sui object IDs are 32-byte hex strings. For URL-friendly subdomains, they're encoded as base36:

```typescript
// 0x0000...0001 -> "1"
// 0xf99aee9f... -> "67yljf2l7io00bjx3t5l34vbow6z79bgkqvblfxvq0raap1yu1"

function objectIdToBase36(objectId: string): string {
  const hex = objectId.replace('0x', '');
  let value = BigInt('0x' + hex);

  const alphabet = '0123456789abcdefghijklmnopqrstuvwxyz';
  let result = '';

  while (value > 0n) {
    result = alphabet[Number(value % 36n)] + result;
    value /= 36n;
  }

  return result || '0';
}
```

### Quilt Packing

Quilts group multiple small resources into a single blob for efficient storage:

```
┌─────────────────────────────────────────────┐
│                  Quilt Blob                  │
├─────────┬─────────┬─────────┬───────────────┤
│ Patch 1 │ Patch 2 │ Patch 3 │    ...        │
│ (file1) │ (file2) │ (file3) │               │
└─────────┴─────────┴─────────┴───────────────┘
```

**Patch ID Format (37 bytes):**
- Bytes 0-31: Quilt blob ID (u256 big-endian)
- Byte 32: Version (currently 0)
- Bytes 33-34: Start offset (big-endian u16)
- Bytes 35-36: End offset (big-endian u16)

```typescript
function derivePatchInternalId(
  quiltBlobIdU256: bigint,
  startOffset: number,
  endOffset: number
): string {
  const bytes = new Uint8Array(37);

  // Blob ID (32 bytes, big-endian)
  for (let i = 31; i >= 0; i--) {
    bytes[31 - i] = Number((quiltBlobIdU256 >> BigInt(i * 8)) & 0xffn);
  }

  // Version (1 byte)
  bytes[32] = 0;

  // Start offset (2 bytes, big-endian)
  bytes[33] = (startOffset >> 8) & 0xff;
  bytes[34] = startOffset & 0xff;

  // End offset (2 bytes, big-endian)
  bytes[35] = (endOffset >> 8) & 0xff;
  bytes[36] = endOffset & 0xff;

  return Buffer.from(bytes).toString('hex');
}
```

### Transaction Batching

Sui PTBs have a limit of 1000 Move calls. Each resource requires ~6 calls:

```
MAX_MOVE_CALLS_PER_PTB = 1000
CALLS_PER_RESOURCE = 6
MAX_RESOURCES_PER_TX = 165  // (1000 - overhead) / 6
```

For sites with >165 resources, multiple transactions are generated:

1. First transaction creates the site object
2. Subsequent transactions add resources to the existing site

### Network Configuration

| Network | Package ID | Portal Domain |
|---------|------------|---------------|
| Testnet | `0xf99aee9f21493e1590e7e5a9aea6f343a1f381031a04a732724871fc294be799` | `walrus.site` |
| Mainnet | `0x26eb7ee8688da02c5f671679524e379f0b837a12f1d1d799f255b7eea260ad27` | `wal.app` |

---

## Configuration

### ws-resources.json

Site configuration file placed in the root of your site directory. The SDK will automatically read this file when indexing.

**Notes Publisher Auto-Generation:**
The Notes Publisher app automatically generates `ws-resources.json` when creating a site via `HTMLGenerator`. This includes proper SPA routing, cache headers, and metadata.

**Example Configuration:**

```json
{
  "siteName": "My Awesome Blog",
  "metadata": {
    "creator": "Alice",
    "description": "My personal blog published on Walrus Sites",
    "link": "https://example.com"
  },
  "objectId": "0x...",
  "headers": {
    "/*.html": {
      "Cache-Control": "public, max-age=300, must-revalidate"
    },
    "/*.css": {
      "Cache-Control": "public, max-age=86400, must-revalidate"
    },
    "/*.js": {
      "Cache-Control": "public, max-age=86400, must-revalidate"
    },
    "/images/*": {
      "Cache-Control": "public, max-age=31536000, immutable"
    }
  },
  "routes": {
    "/notes/*": "/index.html",
    "/blog/*": "/index.html"
  },
  "ignore": [
    ".DS_Store",
    ".git",
    "node_modules",
    "*.map",
    "*.log"
  ]
}
```

### Field Reference

| Field | Type | Description |
|-------|------|-------------|
| `siteName` | string | Display name for the site (stored on-chain) |
| `metadata` | object | Key-value metadata stored on-chain (`creator`, `description`, `link`, etc.) |
| `objectId` | string | Existing site object ID (for updates, must start with `0x`) |
| `headers` | object | Path pattern → headers mapping (glob patterns as keys) |
| `routes` | object | Route pattern → target path mapping (for SPA routing) |
| `ignore` | string[] | Glob patterns to exclude from publishing |

### Metadata Fields

| Field | Description |
|-------|-------------|
| `creator` | Site creator/author name |
| `description` | Site description |
| `link` | External link URL |
| `imageUrl` | Site image/icon URL |
| `projectUrl` | Project repository or homepage URL |

### Default Ignore Patterns

```javascript
const DEFAULT_IGNORE_PATTERNS = [
  'ws-resources.json',
  '.git/**',
  '.gitignore',
  '.DS_Store',
  'Thumbs.db',
  '*.swp',
  '*.swo',
  '*~',
  '.env',
  '.env.*',
  'node_modules/**',
  '.idea/**',
  '.vscode/**',
];
```

---

## Examples

### Publish a Static Site

```bash
# Build and publish
node dist/index.js build-index --params '{"dir": "./my-site"}'
node dist/index.js store-quilts --params '{"dir": "./my-site", "epochs": 5, "network": "testnet"}'
node dist/index.js build-create-tx --params '{
  "resources": [...],
  "siteName": "my-site",
  "senderAddress": "0x...",
  "network": "testnet"
}'
```

### Update an Existing Site

```bash
# Check current state and build diff
node dist/index.js build-index --params '{"dir": "./my-site"}'

# Build update transaction
node dist/index.js build-update-tx --params '{
  "siteObjectId": "0x...",
  "resourceOps": [
    {"type": "create", "resource": {...}},
    {"type": "delete", "path": "/old-page.html"}
  ],
  "network": "testnet"
}'
```

### Resolve a Site URL

```bash
# From base36 subdomain
node dist/index.js resolve-domain --params '{"subdomain": "67yljf2l7io00bjx3t5l34vbow6z79bgkqvblfxvq0raap1yu1", "network": "testnet"}'

# From SuiNS name
node dist/index.js resolve-domain --params '{"subdomain": "mysite", "network": "testnet"}'
```

### Convert Object ID Formats

```bash
# Hex to base36
node dist/index.js convert --params '{"hex": "0x0000000000000000000000000000000000000000000000000000000000000001"}'
# Output: {"hex": "0x...", "base36": "1"}

# Base36 to hex
node dist/index.js convert --params '{"base36": "67yljf2l7io00bjx3t5l34vbow6z79bgkqvblfxvq0raap1yu1"}'
# Output: {"hex": "0xf99aee9f...", "base36": "67yljf..."}
```

---

## Testing

### Run All Tests

```bash
npm test
```

### Test Coverage

```bash
npm run test:coverage
```

### Test Structure

```
src/__tests__/
├── utils/
│   ├── base36.test.ts      # Base36 encoding tests
│   ├── base64.test.ts      # Base64url tests
│   └── hash.test.ts        # SHA256 hashing tests
├── publisher/
│   ├── content-types.test.ts   # MIME type detection
│   ├── ws-resources.test.ts    # Config loading
│   ├── resource-index.test.ts  # Directory scanning
│   └── quilt.test.ts           # Quilt packing
├── sui/
│   └── transaction-builder.test.ts  # PTB construction
└── walrus/
    └── blob-storage.test.ts    # Blob storage client
```

### Current Test Stats

- **235 tests passing**
- **9 test files**
- **~300ms execution time**

---

## Error Handling

### Error Codes

| Code | Description |
|------|-------------|
| `CLI_ERROR` | General CLI execution error |
| `UNKNOWN_COMMAND` | Command not found |
| `COMMAND_FAILED` | Command execution failed |
| `INVALID_PARAMS` | Invalid or missing parameters |
| `NETWORK_ERROR` | Network request failed |
| `STORAGE_ERROR` | Blob storage failed |
| `TRANSACTION_ERROR` | Transaction building failed |

### Progress Events (stderr)

During long operations, progress events are written to stderr as JSON:

```json
{"type": "progress", "phase": "uploading", "file": "/index.html", "bytes": 1234, "totalBytes": 5678}
{"type": "progress", "phase": "signing", "message": "Signing transaction 1/2"}
{"type": "progress", "phase": "executing", "message": "Executing transaction 1/2"}
```

---

## License

MIT License - Part of the Notes Publisher project.

## Related Documentation

- [CLAUDE.md](../../../../CLAUDE.md) - Project instructions and architecture
- [app-design.md](../../../../app-design.md) - macOS app design specs
- [html-design.md](../../../../html-design.md) - Generated HTML/CSS specs

## External References

- [Walrus Sites Documentation](https://docs.walrus.site)
- [Sui SDK Documentation](https://sdk.mystenlabs.com)
- [Enoki Documentation](https://docs.enoki.mystenlabs.com)
