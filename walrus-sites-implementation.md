# Walrus Sites Implementation Guide

This document details how to implement Walrus Sites publishing based on analysis of the official [walrus-sites repository](https://github.com/MystenLabs/walrus-sites).

---

## Table of Contents

1. [Overview](#overview)
2. [Architecture](#architecture)
3. [Move Contract Reference](#move-contract-reference)
4. [Data Structures](#data-structures)
5. [Publishing Flow](#publishing-flow)
6. [Walrus Blob Storage](#walrus-blob-storage)
7. [Transaction Building](#transaction-building)
8. [URL Generation](#url-generation)
9. [Network Configuration](#network-configuration)
10. [Implementation in Node.js](#implementation-in-nodejs)
11. [Implementation in Swift](#implementation-in-swift)
12. [Testing](#testing)
13. [Common Pitfalls](#common-pitfalls)

---

## Overview

Walrus Sites is a decentralized website hosting solution built on Sui and Walrus. It works by:

1. Storing website files (HTML, CSS, JS, images) as blobs on **Walrus** (decentralized storage)
2. Creating a **Site object** on **Sui** that indexes these blobs with paths and metadata
3. A **portal** (like `walrus.site`) resolves the Site object and serves the content

### Key Components

| Component | Purpose |
|-----------|---------|
| Walrus | Decentralized blob storage |
| Sui | Blockchain for Site object and resource metadata |
| Site Object | Sui object containing resource index |
| Portal | Web server that resolves sites and serves content |

---

## Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                        Publishing Flow                           │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│   Local Files          Walrus Storage           Sui Blockchain   │
│   ───────────          ──────────────           ──────────────   │
│                                                                  │
│   index.html    ──────►  blob_id_1    ◄────┐                    │
│   styles.css    ──────►  blob_id_2    ◄────┼───►  Site Object   │
│   app.js        ──────►  blob_id_3    ◄────┘     (resources)    │
│                                                                  │
│   For each file:                                                 │
│   1. Compute SHA256 hash                                         │
│   2. Store to Walrus → get blob_id                              │
│   3. Add resource to Site with {path, blob_id, hash, headers}   │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────┐
│                         Serving Flow                             │
├─────────────────────────────────────────────────────────────────┤
│                                                                  │
│   Browser Request                                                │
│   ───────────────                                                │
│   https://abc123.walrus.site/index.html                         │
│          │                                                       │
│          ▼                                                       │
│   Portal (walrus.site)                                          │
│          │                                                       │
│          ├──► Decode base36 subdomain → Sui object ID           │
│          │                                                       │
│          ├──► Fetch Site object from Sui                        │
│          │                                                       │
│          ├──► Find resource for path "/index.html"              │
│          │                                                       │
│          ├──► Get blob_id from resource                         │
│          │                                                       │
│          ├──► Fetch blob from Walrus aggregator                 │
│          │                                                       │
│          ├──► Verify hash matches blob_hash                     │
│          │                                                       │
│          └──► Return content with headers                       │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
```

---

## Move Contract Reference

**Source:** `walrus-sites/move/walrus_site/sources/site.move`

### Site Struct

```move
public struct Site has key, store {
    id: UID,
    name: String,
    link: Option<String>,
    image_url: Option<String>,
    description: Option<String>,
    project_url: Option<String>,
    creator: Option<String>,
}
```

### Resource Struct

Resources are stored as **dynamic fields** on the Site object, keyed by `ResourcePath`.

```move
public struct Resource has drop, store {
    path: String,
    headers: vec_map::VecMap<String, String>,
    blob_id: u256,
    blob_hash: u256,
    range: Option<Range>,
}

public struct Range has drop, store {
    start: Option<u64>,  // inclusive lower bound
    end: Option<u64>,    // exclusive upper bound
}

public struct ResourcePath has copy, drop, store {
    path: String,
}
```

### Routes Struct

Routes allow URL rewriting (e.g., `/` → `/index.html`).

```move
public struct Routes has drop, store {
    route_list: vec_map::VecMap<String, String>,
}
```

### Key Functions

| Function | Signature | Purpose |
|----------|-----------|---------|
| `new_site` | `(name: String, metadata: Metadata): Site` | Create new site |
| `new_resource` | `(path: String, blob_id: u256, blob_hash: u256, range: Option<Range>): Resource` | Create resource |
| `new_range_option` | `(start: Option<u64>, end: Option<u64>): Option<Range>` | Create optional range |
| `add_header` | `(resource: &mut Resource, name: String, value: String)` | Add HTTP header |
| `add_resource` | `(site: &mut Site, resource: Resource)` | Add resource as dynamic field |
| `remove_resource_if_exists` | `(site: &mut Site, path: String): Option<Resource>` | Remove resource |
| `create_routes` | `(site: &mut Site)` | Initialize routes |
| `insert_route` | `(site: &mut Site, route: String, resource_path: String)` | Add route |
| `burn` | `(site: Site)` | Delete site |

### Metadata Module

```move
// In metadata.move
public struct Metadata has drop {
    link: Option<String>,
    image_url: Option<String>,
    description: Option<String>,
    project_url: Option<String>,
    creator: Option<String>,
}

public fun new_metadata(
    link: Option<String>,
    image_url: Option<String>,
    description: Option<String>,
    project_url: Option<String>,
    creator: Option<String>,
): Metadata
```

---

## Data Structures

### SuiResource (TypeScript representation)

```typescript
interface SuiResource {
  path: string;                    // e.g., "/index.html"
  headers: Map<string, string>;    // e.g., {"content-type": "text/html"}
  blob_id: bigint;                 // u256 - Walrus blob ID
  blob_hash: bigint;               // u256 - SHA256 of content (little-endian)
  range: {
    start: bigint | null;
    end: bigint | null;
  } | null;
}
```

### Required HTTP Headers

Every resource should have at minimum:

| Header | Value | Description |
|--------|-------|-------------|
| `content-type` | e.g., `text/html` | MIME type of the content |
| `content-encoding` | `identity` | Encoding (identity = no compression) |

### Workspace Config (`ws-resources.json`)

The official CLI uses a JSON config to drive headers/routes/metadata and to persist the site id for later updates:

- `headers`: glob -> header map (keys coerced to lowercase; longest match wins).
- `routes`: pattern -> resource path (consumed by the portal for rewrites).
- `metadata` / `site_name`: default Display + name values.
- `object_id`: written after first publish/deploy so subsequent runs update instead of recreate.
- `ignore`: glob patterns skipped before hashing/uploading.

Without this file you lose routes/metadata overrides and automatic update targeting.

### Content Type Detection

```typescript
const CONTENT_TYPES: Record<string, string> = {
  '.html': 'text/html',
  '.htm': 'text/html',
  '.css': 'text/css',
  '.js': 'application/javascript',
  '.json': 'application/json',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.gif': 'image/gif',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.ttf': 'font/ttf',
  '.txt': 'text/plain',
  '.xml': 'application/xml',
  '.pdf': 'application/pdf',
};

function getContentType(filename: string): string {
  const ext = path.extname(filename).toLowerCase();
  return CONTENT_TYPES[ext] || 'application/octet-stream';
}
```

---

## Publishing Flow

### Step 1: Prepare Files

1. Read all files from the site directory
2. For each file:
   - Determine the **resource path** (relative URL path, e.g., `/index.html`)
   - Read the file content as bytes
   - Compute **SHA256 hash** of the content
   - Determine **content-type** from file extension

### Step 2: Store Blobs to Walrus

For each file, store to Walrus HTTP API:

```bash
PUT https://publisher.walrus-testnet.walrus.space/v1/blobs?epochs=5
Content-Type: application/octet-stream
Body: <file bytes>
```

**Response (newly created):**
```json
{
  "newlyCreated": {
    "blobObject": {
      "id": "0x...",
      "blobId": "Jqz2KSMu18pygjkC-WVEQqtUZRo18-cuf_566VZSxVo"
    },
    "cost": 1000000
  }
}
```

**Response (already exists):**
```json
{
  "alreadyCertified": {
    "blobId": "Jqz2KSMu18pygjkC-WVEQqtUZRo18-cuf_566VZSxVo",
    "endEpoch": 100
  }
}
```

### Step 3: Build Sui Transaction

Build a Programmable Transaction Block (PTB) with Move calls:

```
1. metadata::new_metadata(link, image_url, description, project_url, creator) → metadata
2. site::new_site(name, metadata) → site
3. For each resource:
   a. site::new_range_option(null, null) → range
   b. site::new_resource(path, blob_id, blob_hash, range) → resource
   c. site::add_header(resource, "content-type", contentType)
   d. site::add_header(resource, "content-encoding", "identity")
   e. site::add_resource(site, resource)
4. transfer_objects([site], sender)
```

### Step 4: Sign and Execute

- Sign transaction with wallet (or zkLogin)
- Execute on Sui RPC
- Extract site object ID from `effects.created`

### Step 5: Generate URL

Convert object ID to base36 for the URL subdomain.

---

## Walrus Blob Storage

### HTTP API Endpoints

| Network | Publisher URL | Aggregator URL |
|---------|--------------|----------------|
| Testnet | `https://publisher.walrus-testnet.walrus.space` | `https://aggregator.walrus-testnet.walrus.space` |
| Mainnet | `https://publisher.walrus.space` | `https://aggregator.walrus.space` |

### Store Blob

```http
PUT /v1/blobs?epochs=<N>
Content-Type: application/octet-stream

<binary data>
```

**Parameters:**
- `epochs`: Number of epochs to store (minimum 1)
- `deletable`: If true, blob can be deleted before expiration

### Read Blob

```http
GET /v1/blobs/<blob_id>
```

### Blob ID Format

Walrus blob IDs are **base64url-encoded** 32-byte values.

Example: `Jqz2KSMu18pygjkC-WVEQqtUZRo18-cuf_566VZSxVo`

### Converting Blob ID to u256

The Move contract expects `blob_id` as `u256`. Convert from base64url:

```typescript
function blobIdToU256(blobId: string): bigint {
  // Decode base64url to bytes
  const bytes = Buffer.from(blobId, 'base64url');

  // Ensure 32 bytes (pad if necessary)
  const padded = Buffer.alloc(32);
  bytes.copy(padded);

  // Convert to big-endian hex string and then to bigint
  // Note: Walrus uses big-endian for blob IDs
  let hex = '0x';
  for (let i = 0; i < 32; i++) {
    hex += padded[i].toString(16).padStart(2, '0');
  }
  return BigInt(hex);
}
```

### Quilts and Patch IDs (real CLI behavior)

- The Rust CLI stores resources as **quilts** (grouped blobs) instead of one-blob-per-file.
- Each resource gets header `x-wal-quilt-patch-internal-id`; if present, portals fetch from `/v1/blobs/by-quilt-patch-id/<patchId>` using that header plus the quilt blob id.
- Patch ids are derived from the quilt blob id + version/start/end bytes and encoded base64url (see `portal/common/lib/src/quilt.ts`).
- Skipping quilts is possible, but you lose packing/dedup and diverge from portal expectations.

### Hash encoding expectations

- On-chain `blob_hash` must be a `u256` created from **little-endian SHA256** bytes (CLI reverses the digest before constructing the u256).
- Portal compares `blob_hash` serialized to **base64** against `base64(sha256(body))`. If you keep hex or big-endian hashes, integrity checks will fail.

### Size and identifier limits

- Resource identifier (path) cap: 2050 bytes when BCS-serialized (`MAX_IDENTIFIER_SIZE`).
- Very large files are chunked into quilts respecting shard limits and `--max-quilt-size` (default 512 MiB). Files above the theoretical quilt cap are rejected.
- Content-types cover the full MDN list; unknown extensions fall back to `application/octet-stream`.

---

## Transaction Building

### Using @mysten/sui SDK

```typescript
import { Transaction } from '@mysten/sui/transactions';

const TESTNET_PACKAGE = '0xf99aee9f21493e1590e7e5a9aea6f343a1f381031a04a732724871fc294be799';

function buildCreateSiteTransaction(
  packageId: string,
  siteName: string,
  resources: Array<{
    path: string;
    blobId: bigint;
    blobHash: bigint;
    contentType: string;
  }>,
  senderAddress: string
): Transaction {
  const tx = new Transaction();

  // 1. Create metadata (all optional fields as null)
  const metadata = tx.moveCall({
    target: `${packageId}::metadata::new_metadata`,
    arguments: [
      tx.pure.option('string', null),
      tx.pure.option('string', null),
      tx.pure.option('string', null),
      tx.pure.option('string', null),
      tx.pure.option('string', null),
    ],
  });

  // 2. Create site
  const site = tx.moveCall({
    target: `${packageId}::site::new_site`,
    arguments: [
      tx.pure.string(siteName),
      metadata,
    ],
  });

  // 3. Add each resource
  for (const res of resources) {
    // Create range option (null for no byte range)
    const rangeOpt = tx.moveCall({
      target: `${packageId}::site::new_range_option`,
      arguments: [
        tx.pure.option('u64', null),
        tx.pure.option('u64', null),
      ],
    });

    // Create resource
    const resource = tx.moveCall({
      target: `${packageId}::site::new_resource`,
      arguments: [
        tx.pure.string(res.path),
        tx.pure.u256(res.blobId),
        tx.pure.u256(res.blobHash),
        rangeOpt,
      ],
    });

    // Add content-type header
    tx.moveCall({
      target: `${packageId}::site::add_header`,
      arguments: [
        resource,
        tx.pure.string('content-type'),
        tx.pure.string(res.contentType),
      ],
    });

    // Add content-encoding header
    tx.moveCall({
      target: `${packageId}::site::add_header`,
      arguments: [
        resource,
        tx.pure.string('content-encoding'),
        tx.pure.string('identity'),
      ],
    });

    // Add resource to site
    tx.moveCall({
      target: `${packageId}::site::add_resource`,
      arguments: [site, resource],
    });
  }

  // 4. Transfer site to sender
  tx.transferObjects([site], senderAddress);

  return tx;
}
```

### Transaction Limits

- **Max Move calls per PTB:** 1000
- For sites with many resources, split across multiple transactions
- Each resource requires ~3-4 Move calls (new_range_option, new_resource, add_header x2, add_resource)

---

## URL Generation

### Base36 Encoding

Site URLs use base36-encoded object IDs as subdomains:

```
https://{base36(object_id)}.walrus.site
```

### Base36 Algorithm

```typescript
function bytesToBase36(bytes: Uint8Array): string {
  const BASE36 = '0123456789abcdefghijklmnopqrstuvwxyz';
  const base = BASE36.length;
  const size = bytes.length * 2;
  const encoding = new Array(size).fill(0);

  let high = size - 1;
  for (const digit of bytes) {
    let carry = digit;
    let it = size - 1;
    while (it > high || carry !== 0) {
      carry += 256 * encoding[it];
      encoding[it] = carry % base;
      carry = Math.floor(carry / base);
      it--;
    }
    high = it;
  }

  // Skip leading zeros and convert to characters
  const skip = encoding.findIndex(v => v !== 0);
  return encoding.slice(skip).map(c => BASE36[c]).join('');
}

function objectIdToBase36(objectId: string): string {
  // Remove 0x prefix and convert hex to bytes
  const hex = objectId.startsWith('0x') ? objectId.slice(2) : objectId;
  const bytes = new Uint8Array(hex.match(/.{2}/g)!.map(b => parseInt(b, 16)));
  return bytesToBase36(bytes);
}

// Example:
// objectIdToBase36('0x05fb8843a23017cbf1c907bd559a2d6191b77bc595d4c83853cca14cc784c0a8')
// → '5d8t4gd5q8x4xcfyctpygyr5pnk85x54o7ndeq2j4pg9l7rmw'
```

### URL Formats

| Network | URL Pattern |
|---------|-------------|
| Testnet | `https://{base36_id}.walrus.site` |
| Mainnet | `https://{base36_id}.wal.app` |

---

## Network Configuration

### Testnet

```yaml
package: 0xf99aee9f21493e1590e7e5a9aea6f343a1f381031a04a732724871fc294be799
sui_rpc: https://fullnode.testnet.sui.io:443
sui_graphql: https://sui-testnet.mystenlabs.com/graphql
walrus_publisher: https://publisher.walrus-testnet.walrus.space
walrus_aggregator: https://aggregator.walrus-testnet.walrus.space
portal: walrus.site
```

### Mainnet

```yaml
package: 0x26eb7ee8688da02c5f671679524e379f0b837a12f1d1d799f255b7eea260ad27
sui_rpc: https://fullnode.mainnet.sui.io:443
sui_graphql: https://sui-mainnet.mystenlabs.com/graphql
walrus_publisher: https://publisher.walrus.space
walrus_aggregator: https://aggregator.walrus.space
portal: wal.app
```

---

## CLI & Portal Parity Checklist

- **Commands:** `deploy` (publish or update using persisted `object_id`), `publish`, `update`, `update-resources` (targeted replacements), `destroy` (removes routes/resources then burns), `list-directory` (writes directory indexes), `sitemap`, `convert` (hex ↔ base36).
- **Flags to mirror:** `--dry-run` (estimates Walrus cost and prompts), `--permanent` (non-deletable), `--max-quilt-size` (defaults 512 MiB), `--list-directory` (rewrites `index.html` listings), `--ws-resources <path>`, `--gas-budget`, `--epochs|--end-epoch|--earliest-expiry-time`.
- **Preprocessing:** `list-directory` and `ignore` patterns in `ws-resources.json` decide which files are hashed/stored; `ws-resources.json` itself is always skipped.
- **Dynamic fields:** Portal derives dynamic field IDs for resources/routes (no full scans) using the known Move type tags.
- **Routing/404:** Portal fetches requested path; if 404, it consults `routes` DF, then `/404.html` fallback, else portal 404 page.
- **Resolution:** Non-SuiNS subdomains can be treated as base36 object ids if `b36DomainResolutionSupport` is enabled; otherwise resolve via SuiNS. Hardcoded landing page object id is fetched via premium RPC path.
- **Block/allow lists:** Portal enforces allowlist/blocklist before fetching resources; base this on configured resolvers.
- **Integrity:** Portal hashes aggregator responses and compares to stored `blob_hash` (base64 of u256); mismatched endianness/encoding will break serving.

---

## SDK Design (full parity with CLI + portal)

Goal: one cohesive SDK (TypeScript-first; Swift bindings can mirror) that covers storage, quilts, ws-resources, Sui transactions, and portal resolution/serving. Two roles:

- **Publisher SDK** — create/update/destroy sites, update resources, preprocess dirs, manage quilts, honor ws-resources.json.
- **Portal SDK** — resolve domains (base36/SuiNS), fetch/verify resources, apply routes/404, enforce block/allow lists, hash-check aggregator responses.

### Core modules and types
- `NetworkConfig`: `{ packageId, rpcUrl, aggregatorUrl, publisherUrl, portalDomain, b36DomainResolutionSupport, premiumRpcUrls?: string[], standardRpcUrls?: string[] }`.
- `WsResources`: `{ headers?: Record<string, Record<string,string>>; routes?: Record<string,string>; metadata?: Metadata; siteName?: string; objectId?: string; ignore?: string[]; }`.
- `EpochSpec`: `{ epochs?: number|"max"; endEpoch?: number; earliestExpiryTime?: Date; permanent?: boolean; }`.
- `ResourceDescriptor`: `{ path: string; fullPath: string; headers: Record<string,string>; contentType: string; blobHashLe: bigint; blobIdU256?: bigint; quiltPatchInternalIdHex?: string; unencodedSize: number; }`.
- `PublishOptions`: `{ dir: string; listDirectory?: boolean; wsResourcesPath?: string; maxQuiltSize?: ByteSize; dryRun?: boolean; gasBudget?: bigint; siteName?: string; siteObjectId?: string; epochs: EpochSpec; wallet: WalletAdapter; walrusContext?: string; }`.
- `DiffSummary`: resource ops, route ops, metadata/site-name ops, blob deletions.
- `PortalFetchResult`: `{ body: ArrayBuffer; headers: Headers; objectId: string; objectVersion: string; blobOrPatchId: string; }`.

### Publisher SDK surface
- `loadWsResources(path?, dir?): Promise<{config: WsResources, path?: string}>`
- `preprocessDirectory(dir, ignorePatterns): void` — list-directory behavior; skips ws-resources.json and replaces index.html listings.
- `buildResourceIndex(dir, wsResources, opts): ResourceDescriptor[]` — applies ignore; longest-match headers; MDN content types; enforces MAX_IDENTIFIER_SIZE; normalizes separators.
- `storeQuilts(resources, {epochs, permanent, maxQuiltSize, walrusClient}): StoredResource[]` — packs quilts, returns blobId u256 + quilt patch header when applicable.
- `computeDiff(remoteSite, localSite): SiteDataDiff` — resource ops, routes, metadata, name.
- `buildTransactions(diff, {packageId, gasBudget, siteName, metadata}): ProgrammableTransaction[]` — respects PTB move-call limits, batches resources/routes, supports destroy.
- High-level flows:
  - `publishSite(options: PublishOptions): PublishResult` (create if no objectId, else update)
  - `updateResources(options: PublishOptions & { resources: LocalToSitePath[] }): UpdateResult` (delete/create pairs for specific resources)
  - `destroySite({siteObjectId, wallet, gasBudget}): DestroyResult` (delete routes/resources then burn; deletes Walrus blobs if deletable)
  - `sitemap({siteObjectIdOrName, network}): Routes` (needs walrus_package)
  - `convertIdToBase36(hexId): string`
- Cross-cutting:
  - `dryRun` mode: computes Walrus cost, prompts/returns estimate.
  - `permanent` toggle for Walrus storage.
  - `walrusContext` passthrough to CLI when shelling out is desired.

### Portal SDK surface
- `resolveDomain({host, path}, config): Promise<{objectId: string, resolvedFrom: "b36"|"suins"|"hardcoded"} | RedirectResponse | NotFound>`
- `fetchResource(objectId, path, {blocklist?, allowlist?, rpcSelector?, aggregatorUrl}): Promise<PortalFetchResult | HttpError>`
  - Derives dynamic field id for resource (no full scans)
  - Follows display-based redirect (object display “walrus site address”)
  - Fetches routes DF and applies longest-match pattern if initial fetch is 404
  - Attempts `/404.html` then portal 404 page
  - Handles quilt vs blob path (uses `x-wal-quilt-patch-internal-id` header)
  - Verifies integrity: `base64(sha256(body))` must equal stored `blob_hash` (base64 of u256 LE)
  - Returns resource version/object id headers
- `fetchRoutes(objectId): Promise<Routes|undefined>` (derive DF id)
- `resolveSubdomain(subdomain, {b36Support, suinsResolver}): Promise<string|HttpError>`
- `base36ToHex` / `hexToBase36`
- `blocklist/allowlist` helpers wired before fetching.

### Implementation hints
- Storage client wraps Walrus HTTP API (publisher/aggregator) and can delegate to `walrus store-quilt` CLI for parity; otherwise reimplement quilt id derivation + patch header exactly as Rust (`portal/common/lib/src/quilt.ts`).
- Hashing: always reverse SHA256 digest before u256; serialize u256 to base64 for portal comparison.
- Content types: mirror `site-builder/src/site/content.rs`; default to `application/octet-stream`.
- Batching: enforce Move call cap (1000) and batch resource ops; reserve headroom for routes/name/transfer.
- Error typing: distinguish integrity failures, blocklist hits, routing misses, SuiNS lookup failures, stale object refs.
- Swift bindings: expose the same shapes, using Data/structs; a node bridge can run quilt store if Rust CLI is unavailable.

---

### TypeScript SDK skeleton (signatures)

These signatures force callers to supply the right data and make implementers cover all parity items.

```ts
// Types
export interface NetworkConfig {
  packageId: string;
  rpcUrl: string;
  aggregatorUrl: string;
  publisherUrl: string;
  portalDomain: string;
  b36DomainResolutionSupport: boolean;
  premiumRpcUrls?: string[];
  standardRpcUrls?: string[];
}

export interface EpochSpec {
  epochs?: number | "max";
  endEpoch?: number;
  earliestExpiryTime?: Date;
  permanent?: boolean;
}

export interface WsResources {
  headers?: Record<string, Record<string, string>>;
  routes?: Record<string, string>;
  metadata?: Metadata;
  siteName?: string;
  objectId?: string;
  ignore?: string[];
}

export interface ResourceDescriptor {
  path: string;
  fullPath: string;
  headers: Record<string, string>;
  contentType: string;
  blobHashLe: bigint;
  blobIdU256?: bigint;
  quiltPatchInternalIdHex?: string;
  unencodedSize: number;
}

export interface PublishOptions {
  dir: string;
  listDirectory?: boolean;
  wsResourcesPath?: string;
  maxQuiltSize?: number; // bytes
  dryRun?: boolean;
  gasBudget?: bigint;
  siteName?: string;
  siteObjectId?: string;
  epochs: EpochSpec;
  wallet: WalletAdapter; // signer abstraction
  walrusContext?: string;
  network: NetworkConfig;
}

export interface PublishResult {
  siteObjectId: string;
  base36Id: string;
  summary: DiffSummary;
  txDigests: string[];
  storedBlobs: string[]; // Walrus ids
}

export interface UpdateResourcesOptions extends PublishOptions {
  resources: Array<{ filePath: string; sitePath: string }>;
}

export interface PortalFetchResult {
  body: ArrayBuffer;
  headers: Headers;
  objectId: string;
  objectVersion: string;
  blobOrPatchId: string;
}

// Publisher SDK
export class PublisherSDK {
  constructor(private readonly network: NetworkConfig) {}

  loadWsResources(path?: string, dir?: string): Promise<{ config: WsResources; path?: string }>;

  preprocessDirectory(dir: string, ignorePatterns?: string[]): Promise<void>;

  buildResourceIndex(
    dir: string,
    ws: WsResources,
    opts?: { maxIdentifierSize?: number }
  ): Promise<ResourceDescriptor[]>;

  storeQuilts(
    resources: ResourceDescriptor[],
    epochs: EpochSpec,
    opts?: { maxQuiltSize?: number; permanent?: boolean; walrusContext?: string; dryRun?: boolean }
  ): Promise<ResourceDescriptor[]>; // fills blobIdU256 + quiltPatchInternalIdHex

  fetchRemoteSite(siteId: string): Promise<SiteData>; // resources/routes/metadata/name

  computeDiff(local: SiteData, remote: SiteData): DiffSummary & { ops: SiteDataDiff };

  buildTransactions(diff: SiteDataDiff, opts: { gasBudget?: bigint; siteName?: string; metadata?: Metadata; siteId?: string }): Promise<ProgrammableTransaction[]>;

  publishSite(options: PublishOptions): Promise<PublishResult>;

  updateResources(options: UpdateResourcesOptions): Promise<PublishResult>;

  destroySite(opts: { siteObjectId: string; wallet: WalletAdapter; gasBudget?: bigint; walrusContext?: string }): Promise<{ txDigests: string[]; deletedBlobs: string[] }>;

  sitemap(target: string): Promise<Routes>; // hex id or suins name

  convertIdToBase36(hexId: string): string;
}

// Portal SDK
export class PortalSDK {
  constructor(private readonly network: NetworkConfig, private readonly rpcSelector: RpcSelector) {}

  resolveSubdomain(subdomain: string): Promise<string | RedirectResponse | HttpError>; // returns objectId hex

  resolveDomain(host: string, path: string): Promise<{ objectId: string; resolvedFrom: "b36" | "suins" | "hardcoded" } | RedirectResponse | HttpError>;

  fetchRoutes(objectId: string): Promise<Routes | undefined>;

  fetchResource(
    objectId: string,
    path: string,
    opts?: { blocklist?: Blocklist; allowlist?: Allowlist }
  ): Promise<PortalFetchResult | HttpError>;

  verifyIntegrity(body: ArrayBuffer, blobHashBase64: string): boolean; // uses base64(u256 LE)

  base36ToHex(b36: string): string;
  hexToBase36(hex: string): string;
}
```

Interfaces above force any implementation to:
- Honor quilts (quilt patch id on `storeQuilts`, quilt vs blob in `fetchResource`).
- Respect ws-resources config, ignores, routing, metadata/site name, content types, identifier limits.
- Enforce hashing/endianness/base64 via `verifyIntegrity`.
- Support full CLI parity flows (publish/update/update-resources/destroy/sitemap/convert) and portal flow (resolve, routes, 404 routing, block/allow).
- Keep batching/Move-call limits encapsulated in `buildTransactions`.

---

## Implementation in Node.js

### Using the Bundled Node.js

Notes Publisher bundles Node.js for both Sui transaction building and Astro site generation. The bundled binaries are at:

```
Resources/CLI/node/{arm64|x86_64}/bin/
├── node      # Node.js runtime
├── npm       # Package manager
└── npx       # Package runner
```

**Swift Integration:**

```swift
// Get bundled Node.js path
let nodePath = CLIBinaryResolver.shared.binaryPath(for: .node)

// Get environment with proper PATH and NODE_PATH
let env = CLIBinaryResolver.shared.nodeEnvironment()

// Execute Node.js script
let result = try await CLIExecutor().execute(
    tool: .node,
    arguments: ["sui-bridge.js", "--command", "create-site", "--input", jsonInput],
    environment: env,
    workingDirectory: scriptsDirectory
)
```

**Key Services:**
- `CLIBinaryResolver` - Resolves bundled binary paths with architecture detection (arm64/x86_64)
- `NodeService` - Swift wrapper for Node.js/npm operations
- `SuiBridgeService` - Calls `sui-bridge.js` for Sui transactions
- `AstroService` - Generates static sites using bundled Node.js

The `sui-bridge.js` script handles:
- Transaction building with @mysten/sui SDK
- zkLogin signature generation
- Transaction execution on Sui network
- If you want portal parity, either shell out to the Rust `walrus` binary to `store-quilt` or replicate its behavior (quilt packing + `x-wal-quilt-patch-internal-id` header + base64 u256 hashes) instead of raw single-blob uploads.

### Complete Example

```typescript
import { Transaction } from '@mysten/sui/transactions';
import { SuiClient, getFullnodeUrl } from '@mysten/sui/client';
import { Ed25519Keypair } from '@mysten/sui/keypairs/ed25519';
import * as crypto from 'crypto';
import * as fs from 'fs';
import * as path from 'path';

const TESTNET_PACKAGE = '0xf99aee9f21493e1590e7e5a9aea6f343a1f381031a04a732724871fc294be799';
const WALRUS_PUBLISHER = 'https://publisher.walrus-testnet.walrus.space';

interface StoredBlob {
  path: string;
  blobId: string;
  blobIdU256: bigint;
  blobHash: bigint;
  contentType: string;
}

// Step 1: Store files to Walrus
async function storeToWalrus(
  filePath: string,
  epochs: number = 5
): Promise<{ blobId: string }> {
  const content = fs.readFileSync(filePath);

  const response = await fetch(`${WALRUS_PUBLISHER}/v1/blobs?epochs=${epochs}`, {
    method: 'PUT',
    headers: { 'Content-Type': 'application/octet-stream' },
    body: content,
  });

  const result = await response.json();

  if (result.newlyCreated) {
    return { blobId: result.newlyCreated.blobObject.blobId };
  } else if (result.alreadyCertified) {
    return { blobId: result.alreadyCertified.blobId };
  }

  throw new Error('Failed to store blob');
}

// Step 2: Compute blob hash (SHA256 as little-endian u256)
function computeBlobHash(content: Buffer): bigint {
  const hash = crypto.createHash('sha256').update(content).digest();
  // Convert to little-endian u256
  const reversed = Buffer.from(hash).reverse();
  return BigInt('0x' + reversed.toString('hex'));
}

// Step 3: Convert blob ID to u256
function blobIdToU256(blobId: string): bigint {
  const bytes = Buffer.from(blobId, 'base64url');
  const padded = Buffer.alloc(32);
  bytes.copy(padded);
  let hex = '0x';
  for (let i = 0; i < 32; i++) {
    hex += padded[i].toString(16).padStart(2, '0');
  }
  return BigInt(hex);
}

// Step 4: Process directory
async function processDirectory(
  dirPath: string,
  epochs: number = 5
): Promise<StoredBlob[]> {
  const results: StoredBlob[] = [];

  async function processFile(filePath: string, basePath: string) {
    const relativePath = '/' + path.relative(basePath, filePath).replace(/\\/g, '/');
    const content = fs.readFileSync(filePath);

    console.log(`Storing ${relativePath}...`);
    const { blobId } = await storeToWalrus(filePath, epochs);

    const ext = path.extname(filePath).toLowerCase();
    const contentTypes: Record<string, string> = {
      '.html': 'text/html',
      '.css': 'text/css',
      '.js': 'application/javascript',
      '.json': 'application/json',
      '.png': 'image/png',
      '.jpg': 'image/jpeg',
      '.svg': 'image/svg+xml',
    };

    results.push({
      path: relativePath,
      blobId,
      blobIdU256: blobIdToU256(blobId),
      blobHash: computeBlobHash(content),
      contentType: contentTypes[ext] || 'application/octet-stream',
    });
  }

  async function walk(dir: string, basePath: string) {
    const entries = fs.readdirSync(dir, { withFileTypes: true });
    for (const entry of entries) {
      const fullPath = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        await walk(fullPath, basePath);
      } else {
        await processFile(fullPath, basePath);
      }
    }
  }

  await walk(dirPath, dirPath);
  return results;
}

// Step 5: Build transaction
function buildTransaction(
  siteName: string,
  resources: StoredBlob[],
  senderAddress: string
): Transaction {
  const tx = new Transaction();

  const metadata = tx.moveCall({
    target: `${TESTNET_PACKAGE}::metadata::new_metadata`,
    arguments: [
      tx.pure.option('string', null),
      tx.pure.option('string', null),
      tx.pure.option('string', null),
      tx.pure.option('string', null),
      tx.pure.option('string', null),
    ],
  });

  const site = tx.moveCall({
    target: `${TESTNET_PACKAGE}::site::new_site`,
    arguments: [tx.pure.string(siteName), metadata],
  });

  for (const res of resources) {
    const rangeOpt = tx.moveCall({
      target: `${TESTNET_PACKAGE}::site::new_range_option`,
      arguments: [
        tx.pure.option('u64', null),
        tx.pure.option('u64', null),
      ],
    });

    const resource = tx.moveCall({
      target: `${TESTNET_PACKAGE}::site::new_resource`,
      arguments: [
        tx.pure.string(res.path),
        tx.pure.u256(res.blobIdU256),
        tx.pure.u256(res.blobHash),
        rangeOpt,
      ],
    });

    tx.moveCall({
      target: `${TESTNET_PACKAGE}::site::add_header`,
      arguments: [resource, tx.pure.string('content-type'), tx.pure.string(res.contentType)],
    });

    tx.moveCall({
      target: `${TESTNET_PACKAGE}::site::add_header`,
      arguments: [resource, tx.pure.string('content-encoding'), tx.pure.string('identity')],
    });

    tx.moveCall({
      target: `${TESTNET_PACKAGE}::site::add_resource`,
      arguments: [site, resource],
    });
  }

  tx.transferObjects([site], senderAddress);
  return tx;
}

// Step 6: Base36 encoding
function objectIdToBase36(objectId: string): string {
  const BASE36 = '0123456789abcdefghijklmnopqrstuvwxyz';
  const hex = objectId.startsWith('0x') ? objectId.slice(2) : objectId;
  const bytes = new Uint8Array(hex.match(/.{2}/g)!.map(b => parseInt(b, 16)));

  const size = bytes.length * 2;
  const encoding = new Array(size).fill(0);
  let high = size - 1;

  for (const digit of bytes) {
    let carry = digit;
    let it = size - 1;
    while (it > high || carry !== 0) {
      carry += 256 * encoding[it];
      encoding[it] = carry % 36;
      carry = Math.floor(carry / 36);
      it--;
    }
    high = it;
  }

  const skip = encoding.findIndex(v => v !== 0);
  return (skip === -1 ? encoding : encoding.slice(skip)).map(c => BASE36[c]).join('');
}

// Main publish function
async function publishSite(
  dirPath: string,
  siteName: string,
  keypair: Ed25519Keypair,
  epochs: number = 5
): Promise<string> {
  const client = new SuiClient({ url: getFullnodeUrl('testnet') });
  const senderAddress = keypair.getPublicKey().toSuiAddress();

  // Store all files to Walrus
  console.log('Storing files to Walrus...');
  const resources = await processDirectory(dirPath, epochs);
  console.log(`Stored ${resources.length} files`);

  // Build transaction
  console.log('Building transaction...');
  const tx = buildTransaction(siteName, resources, senderAddress);

  // Execute transaction
  console.log('Executing transaction...');
  const result = await client.signAndExecuteTransaction({
    transaction: tx,
    signer: keypair,
    options: { showEffects: true },
  });

  // Get site object ID
  const createdObjects = result.effects?.created || [];
  const siteObject = createdObjects.find(obj =>
    obj.owner && typeof obj.owner === 'object' && 'AddressOwner' in obj.owner
  );

  if (!siteObject) {
    throw new Error('Failed to find created site object');
  }

  const siteObjectId = siteObject.reference.objectId;
  const base36Id = objectIdToBase36(siteObjectId);
  const siteUrl = `https://${base36Id}.walrus.site`;

  console.log(`Site published!`);
  console.log(`Object ID: ${siteObjectId}`);
  console.log(`URL: ${siteUrl}`);

  return siteUrl;
}
```

---

## Implementation in Swift

### Key Considerations for Swift/iOS

1. **No direct @mysten/sui equivalent** - Need to use Node.js bridge or build PTB manually
2. **SHA256 available** via CryptoKit
3. **Base64url encoding** requires custom implementation
4. **HTTP API** for Walrus works directly from Swift

### Swift Helper Functions

```swift
import Foundation
import CryptoKit

// Compute SHA256 blob hash as little-endian Data
func computeBlobHash(content: Data) -> Data {
    let hash = SHA256.hash(data: content)
    var bytes = [UInt8](hash)
    bytes.reverse() // Convert to little-endian
    return Data(bytes)
}

// Convert blob hash to hex string for u256
func blobHashToHex(hash: Data) -> String {
    return "0x" + hash.map { String(format: "%02x", $0) }.joined()
}

// Base36 encoding for URL
func objectIdToBase36(_ objectId: String) -> String {
    let base36 = "0123456789abcdefghijklmnopqrstuvwxyz"
    let hex = objectId.hasPrefix("0x") ? String(objectId.dropFirst(2)) : objectId

    var bytes = [UInt8]()
    var index = hex.startIndex
    while index < hex.endIndex {
        let nextIndex = hex.index(index, offsetBy: 2)
        if let byte = UInt8(hex[index..<nextIndex], radix: 16) {
            bytes.append(byte)
        }
        index = nextIndex
    }

    let size = bytes.count * 2
    var encoding = [Int](repeating: 0, count: size)
    var high = size - 1

    for digit in bytes {
        var carry = Int(digit)
        var it = size - 1
        while it > high || carry != 0 {
            carry += 256 * encoding[it]
            encoding[it] = carry % 36
            carry /= 36
            it -= 1
        }
        high = it
    }

    let skip = encoding.firstIndex(where: { $0 != 0 }) ?? 0
    return String(encoding[skip...].map { base36[base36.index(base36.startIndex, offsetBy: $0)] })
}

// Content type detection
func getContentType(for filename: String) -> String {
    let ext = (filename as NSString).pathExtension.lowercased()
    let types: [String: String] = [
        "html": "text/html",
        "css": "text/css",
        "js": "application/javascript",
        "json": "application/json",
        "png": "image/png",
        "jpg": "image/jpeg",
        "jpeg": "image/jpeg",
        "svg": "image/svg+xml",
    ]
    return types[ext] ?? "application/octet-stream"
}
```

---

## Testing

### 1. Test Blob Storage

```bash
# Store a test file
echo "Hello, Walrus!" > test.txt
curl -X PUT "https://publisher.walrus-testnet.walrus.space/v1/blobs?epochs=1" \
  -H "Content-Type: application/octet-stream" \
  --data-binary @test.txt

# Response should include blobId
```

### 2. Test Blob Retrieval

```bash
# Retrieve blob by ID
curl "https://aggregator.walrus-testnet.walrus.space/v1/blobs/<blob_id>"
```

### 3. Test Site Creation (using Sui CLI)

```bash
# If using Sui CLI with traditional wallet
sui client call \
  --package 0xf99aee9f21493e1590e7e5a9aea6f343a1f381031a04a732724871fc294be799 \
  --module site \
  --function new_site \
  --args "Test Site" <metadata_object> \
  --gas-budget 10000000
```

### 4. Test URL Resolution

```bash
# After publishing, test the URL
curl -I "https://<base36_id>.walrus.site/"
```

### 5. Verify Site Object

```bash
# Query site object on Sui
sui client object <site_object_id> --json
```

---

## Common Pitfalls

### 1. Blob ID Format

**Problem:** Using blob ID directly as u256
**Solution:** Decode base64url, pad to 32 bytes, convert to big-endian u256

### 2. Blob Hash Endianness

**Problem:** SHA256 is big-endian, Move expects little-endian u256
**Solution:** Reverse the byte order before conversion

```typescript
// Wrong
const hash = crypto.createHash('sha256').update(content).digest();
const hashU256 = BigInt('0x' + hash.toString('hex'));

// Correct
const hash = crypto.createHash('sha256').update(content).digest();
const reversed = Buffer.from(hash).reverse();
const hashU256 = BigInt('0x' + reversed.toString('hex'));
```

### 3. Missing Headers

**Problem:** Site serves with wrong content type
**Solution:** Always add `content-type` and `content-encoding` headers

### 4. Path Format

**Problem:** Resources not found
**Solution:** Paths must start with `/`, e.g., `/index.html` not `index.html`

### 5. Transaction Size

**Problem:** Too many resources in one transaction
**Solution:** Split across multiple transactions (max ~200 resources per tx)

### 6. Base36 Encoding

**Problem:** URL doesn't resolve
**Solution:** Ensure base36 encoding is correct, no leading zeros stripped incorrectly

### 7. Missing Routes

**Problem:** `/` returns 404
**Solution:** Add a route: `insert_route(site, "/", "/index.html")`

---

## Appendix: File Structure Reference

```
walrus-sites/
├── move/
│   └── walrus_site/
│       └── sources/
│           ├── site.move        # Main Site contract
│           ├── metadata.move    # Metadata struct
│           └── events.move      # Events
├── site-builder/
│   └── src/
│       ├── publish.rs          # Publishing orchestration
│       ├── site/
│       │   ├── builder.rs      # PTB building
│       │   ├── manager.rs      # Site management
│       │   ├── resource.rs     # Resource handling
│       │   └── contracts.rs    # Contract bindings
│       ├── walrus/
│       │   ├── command.rs      # Walrus CLI commands
│       │   └── types.rs        # Walrus types
│       ├── types.rs            # Rust types
│       └── util.rs             # Utilities (base36, etc.)
└── sites-config.testnet-singleton.yaml  # Testnet config
```

---

## References

- [Walrus Sites Documentation](https://docs.wal.app/walrus-sites/)
- [Walrus Sites GitHub](https://github.com/MystenLabs/walrus-sites)
- [Sui Move Documentation](https://docs.sui.io/concepts/sui-move-concepts)
- [@mysten/sui SDK](https://sdk.mystenlabs.com/typescript)
- [Walrus HTTP API](https://docs.wal.app/usage/web-api.html)
