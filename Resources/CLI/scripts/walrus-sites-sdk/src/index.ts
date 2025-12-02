#!/usr/bin/env node

/**
 * Walrus Sites SDK
 *
 * Full CLI parity TypeScript implementation for publishing and serving Walrus Sites.
 * Supports both Publisher SDK (create/update/destroy sites) and Portal SDK (resolve/fetch/verify).
 */

// Re-export all types
export * from './types/index.js';

// Re-export utilities
export * from './utils/index.js';

// Re-export Walrus client
export * from './walrus/index.js';

// Re-export publisher components (excluding conflicting exports)
export {
  CONTENT_TYPES,
  DEFAULT_CONTENT_TYPE,
  getContentType,
  isCompressible,
  isTextFile,
  WS_RESOURCES_FILENAME,
  DEFAULT_IGNORE_PATTERNS,
  loadWsResources,
  validateWsResources,
  getIgnorePatterns,
  shouldIgnore,
  getHeadersForPath,
  matchesPattern,
  resolveRoute,
  getSiteName,
  getMetadata,
  getObjectId,
  buildResourceIndex,
  createResource,
  findResource,
  filterByContentType,
  filterByPattern,
  QuiltPacker,
  storeQuilts,
  derivePatchInternalId,
  encodePatchIdForHeader,
  decodePatchId,
  QUILT_VERSION,
  PATCH_ID_SIZE,
  MAX_PATCH_INDEX,
  PublisherSDK,
  type IndexOptions,
  type IndexResult,
  type QuiltPatch,
  type PackedQuilt,
  type StoredQuilt,
  type StoreQuiltsOptions,
  type PublisherSDKOptions,
} from './publisher/index.js';

// Re-export Sui transaction builder
export * from './sui/index.js';

// Re-export Portal SDK (excluding conflicting exports)
export { PortalSDK, type PortalSDKOptions } from './portal/index.js';

// CLI entry point when run directly
import { runCli } from './cli.js';

// Check if running as CLI
const isMainModule = import.meta.url === `file://${process.argv[1]}`;
if (isMainModule) {
  runCli().catch((error) => {
    console.error(JSON.stringify({
      success: false,
      error: {
        code: 'CLI_ERROR',
        message: error instanceof Error ? error.message : String(error),
        stack: error instanceof Error ? error.stack : undefined,
      },
    }));
    process.exit(1);
  });
}
