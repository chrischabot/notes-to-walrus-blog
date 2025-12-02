/**
 * Site metadata for Display object
 */
export interface Metadata {
  /** External link URL */
  link?: string;
  /** Image URL for site icon/thumbnail */
  imageUrl?: string;
  /** Site description */
  description?: string;
  /** Project URL */
  projectUrl?: string;
  /** Creator identifier */
  creator?: string;
}

/**
 * Workspace resources configuration (ws-resources.json)
 */
export interface WsResources {
  /** Headers mapping: glob pattern -> header key-value pairs */
  headers?: Record<string, Record<string, string>>;
  /** Routes mapping: URL pattern -> resource path */
  routes?: Record<string, string>;
  /** Site metadata */
  metadata?: Metadata;
  /** Site name */
  siteName?: string;
  /** Persisted site object ID for updates */
  objectId?: string;
  /** Glob patterns to ignore */
  ignore?: string[];
}

/**
 * Resource descriptor for a single file
 */
export interface ResourceDescriptor {
  /** URL path (e.g., "/index.html") - must start with "/" */
  path: string;
  /** Full filesystem path */
  fullPath: string;
  /** HTTP headers for this resource */
  headers: Record<string, string>;
  /** Content-Type MIME type */
  contentType: string;
  /** SHA256 hash as little-endian u256 */
  blobHashLe: bigint;
  /** Walrus blob ID as u256 (after storage) */
  blobIdU256?: bigint;
  /** Quilt patch internal ID hex string (for quilt resources) */
  quiltPatchInternalIdHex?: string;
  /** File size in bytes (unencoded) */
  unencodedSize: number;
}

/**
 * Stored resource with blob information
 */
export interface StoredResource extends ResourceDescriptor {
  /** Base64url-encoded blob ID from Walrus */
  blobId: string;
  /** Blob ID converted to u256 */
  blobIdU256: bigint;
}

/**
 * Resource operation for site diff
 */
export type ResourceOp =
  | { type: 'created'; resource: ResourceDescriptor }
  | { type: 'deleted'; path: string; blobId: bigint }
  | { type: 'unchanged'; resource: ResourceDescriptor };

/**
 * Route operation for site diff
 */
export type RouteOp =
  | { type: 'added'; pattern: string; target: string }
  | { type: 'removed'; pattern: string }
  | { type: 'modified'; pattern: string; oldTarget: string; newTarget: string };

/**
 * Site data structure (local or remote)
 */
export interface SiteData {
  /** Site name */
  name: string;
  /** Site metadata */
  metadata?: Metadata;
  /** Resources indexed by path */
  resources: Map<string, ResourceDescriptor>;
  /** Routes indexed by pattern */
  routes: Map<string, string>;
}

/**
 * Diff summary between local and remote site
 */
export interface DiffSummary {
  /** Number of resources to create */
  resourcesCreated: number;
  /** Number of resources to delete */
  resourcesDeleted: number;
  /** Number of unchanged resources */
  resourcesUnchanged: number;
  /** Number of routes to add */
  routesAdded: number;
  /** Number of routes to remove */
  routesRemoved: number;
  /** Whether metadata changed */
  metadataChanged: boolean;
  /** Whether site name changed */
  nameChanged: boolean;
  /** Total bytes to upload */
  bytesToUpload: number;
}

/**
 * Full diff between local and remote site
 */
export interface SiteDataDiff {
  /** Summary statistics */
  summary: DiffSummary;
  /** Resource operations */
  resourceOps: ResourceOp[];
  /** Route operations */
  routeOps: RouteOp[];
  /** New metadata (if changed) */
  newMetadata?: Metadata;
  /** New name (if changed) */
  newName?: string;
}

/**
 * Maximum identifier size in bytes (BCS-serialized)
 */
export const MAX_IDENTIFIER_SIZE = 2050;

/**
 * Default quilt size limit in bytes (512 MiB)
 */
export const DEFAULT_MAX_QUILT_SIZE = 512 * 1024 * 1024;
