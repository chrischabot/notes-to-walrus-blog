import type { WalletAdapter } from './wallet.js';
import type { NetworkConfig, EpochSpec } from './network.js';
import type { DiffSummary } from './resources.js';

/**
 * Options for publishing a site
 */
export interface PublishOptions {
  /** Directory containing site files */
  dir: string;
  /** Whether to generate index.html for directories */
  listDirectory?: boolean;
  /** Path to ws-resources.json */
  wsResourcesPath?: string;
  /** Maximum quilt size in bytes */
  maxQuiltSize?: number;
  /** Dry run mode (estimate costs without storing) */
  dryRun?: boolean;
  /** Gas budget for transaction */
  gasBudget?: bigint;
  /** Site name */
  siteName?: string;
  /** Existing site object ID (for updates) */
  siteObjectId?: string;
  /** Epoch specification for blob storage */
  epochs: EpochSpec;
  /** Wallet adapter for signing */
  wallet: WalletAdapter;
  /** Network configuration */
  network: NetworkConfig;
  /** Optional Walrus context for CLI passthrough */
  walrusContext?: string;
}

/**
 * Options for updating specific resources
 */
export interface UpdateResourcesOptions extends PublishOptions {
  /** Specific resources to update */
  resources: Array<{ filePath: string; sitePath: string }>;
}

/**
 * Options for destroying a site
 */
export interface DestroyOptions {
  /** Site object ID to destroy */
  siteObjectId: string;
  /** Wallet adapter for signing */
  wallet: WalletAdapter;
  /** Gas budget for transaction */
  gasBudget?: bigint;
  /** Network configuration */
  network: NetworkConfig;
  /** Optional Walrus context for blob deletion */
  walrusContext?: string;
}

/**
 * Blob mapping (path to blob ID)
 */
export interface BlobMapping {
  /** Resource path */
  path: string;
  /** Walrus blob ID (base64url) */
  blobId: string;
}

/**
 * Result of publishing a site
 */
export interface PublishResult {
  /** Created/updated site object ID */
  siteObjectId: string;
  /** Base36-encoded site ID for URL */
  base36Id: string;
  /** Full site URL */
  siteUrl: string;
  /** Diff summary */
  summary: DiffSummary;
  /** Transaction digests */
  txDigests: string[];
  /** Stored blob IDs (as strings) */
  storedBlobs: string[];
  /** Whether this was a dry run */
  dryRun?: boolean;
}

/**
 * Result of destroying a site
 */
export interface DestroyResult {
  /** Transaction digests */
  txDigests: string[];
  /** Deleted blob IDs */
  deletedBlobs: string[];
}

/**
 * Cost estimate for dry run
 */
export interface CostEstimate {
  /** Total bytes to store */
  totalBytes: number;
  /** Number of files */
  fileCount: number;
  /** Estimated WAL cost (as string for precision) */
  walCost: string;
  /** Estimated SUI gas cost (as string) */
  suiGas: string;
  /** Number of transactions needed */
  transactionCount: number;
}

/**
 * Progress event types
 */
export type ProgressPhase =
  | 'scanning'
  | 'uploading'
  | 'signing'
  | 'executing'
  | 'complete';

/**
 * Progress event for publishing
 */
export interface ProgressEvent {
  /** Progress phase */
  phase: ProgressPhase;
  /** Current file path (for uploading) */
  file?: string;
  /** Bytes uploaded for current file */
  bytes?: number;
  /** Total bytes for current file */
  totalBytes?: number;
  /** Current file index (1-based) */
  fileIndex?: number;
  /** Total files */
  totalFiles?: number;
  /** Human-readable message */
  message?: string;
}

/**
 * Progress handler callback
 */
export type ProgressHandler = (event: ProgressEvent) => void;

/**
 * Transaction batch for publishing
 */
export interface TransactionBatch {
  /** Transaction index (0-based) */
  index: number;
  /** Total transactions */
  total: number;
  /** Resources in this batch */
  resourceCount: number;
  /** Whether this creates the site */
  createsSite: boolean;
  /** Whether this adds routes */
  addsRoutes: boolean;
}
