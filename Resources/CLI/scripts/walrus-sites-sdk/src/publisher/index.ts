// Content type detection
export { CONTENT_TYPES, DEFAULT_CONTENT_TYPE, getContentType, isCompressible, isTextFile } from './content-types.js';

// Workspace resources configuration
export {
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
} from './ws-resources.js';

// Resource indexing
export {
  buildResourceIndex,
  createResource,
  findResource,
  filterByContentType,
  filterByPattern,
  type IndexOptions,
  type IndexResult,
} from './resource-index.js';

// Quilt packing
export {
  QuiltPacker,
  storeQuilts,
  derivePatchInternalId,
  encodePatchIdForHeader,
  decodePatchId,
  DEFAULT_MAX_QUILT_SIZE,
  QUILT_VERSION,
  PATCH_ID_SIZE,
  MAX_PATCH_INDEX,
  type QuiltPatch,
  type PackedQuilt,
  type StoredQuilt,
  type StoreQuiltsOptions,
} from './quilt.js';

// High-level Publisher SDK
export {
  PublisherSDK,
  type WalletAdapter,
  type PublisherSDKOptions,
} from './publisher-sdk.js';
