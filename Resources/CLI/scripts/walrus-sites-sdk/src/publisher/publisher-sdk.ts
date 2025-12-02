/**
 * Publisher SDK - High-level API for publishing Walrus Sites
 *
 * Orchestrates resource indexing, blob storage, and transaction building
 * for create, update, and destroy operations.
 */

import type {
  NetworkConfig,
  WsResources,
  ResourceDescriptor,
  Metadata,
  SiteData,
  SiteDataDiff,
  DiffSummary,
  ResourceOp,
  RouteOp,
  EpochSpec,
  PublishOptions,
  PublishResult,
} from '../types/index.js';
import { buildResourceIndex, type IndexResult } from './resource-index.js';
import { loadWsResources } from './ws-resources.js';
import { storeQuilts, type StoreQuiltsOptions } from './quilt.js';
import {
  buildCreateSiteTransaction,
  buildUpdateSiteTransaction,
  buildDestroySiteTransaction,
  type BuiltTransactions,
} from '../sui/transaction-builder.js';
import { objectIdToBase36 } from '../utils/base36.js';

/**
 * Wallet adapter interface for signing transactions
 */
export interface WalletAdapter {
  /** Get the wallet address */
  getAddress(): Promise<string>;
  /** Sign and execute a transaction */
  signAndExecuteTransaction(transaction: unknown): Promise<{
    digest: string;
    effects?: {
      created?: Array<{ reference: { objectId: string } }>;
    };
  }>;
}

/**
 * Options for the PublisherSDK
 */
export interface PublisherSDKOptions {
  /** Network configuration */
  network: NetworkConfig;
  /** Wallet adapter for signing */
  wallet?: WalletAdapter;
}

/**
 * High-level Publisher SDK for Walrus Sites
 */
export class PublisherSDK {
  private readonly network: NetworkConfig;
  private wallet?: WalletAdapter;

  constructor(options: PublisherSDKOptions) {
    this.network = options.network;
    this.wallet = options.wallet;
  }

  /**
   * Set the wallet adapter
   */
  setWallet(wallet: WalletAdapter): void {
    this.wallet = wallet;
  }

  /**
   * Load ws-resources.json configuration
   *
   * @param path - Optional path to config file
   * @param dir - Directory to load from
   * @returns Loaded config and path
   */
  async loadWsResources(
    path?: string,
    dir?: string
  ): Promise<{ config: WsResources | null; path?: string }> {
    if (path) {
      // Load from specific path
      const { readFile } = await import('node:fs/promises');
      const content = await readFile(path, 'utf-8');
      const config = JSON.parse(content) as WsResources;
      return { config, path };
    }

    if (dir) {
      const config = await loadWsResources(dir);
      return { config, path: config ? `${dir}/ws-resources.json` : undefined };
    }

    return { config: null };
  }

  /**
   * Build resource index from a directory
   *
   * @param dir - Directory to scan
   * @param wsResources - Optional ws-resources config
   * @returns Index result
   */
  async buildResourceIndex(dir: string, wsResources?: WsResources): Promise<IndexResult> {
    return buildResourceIndex(dir, { config: wsResources ?? undefined });
  }

  /**
   * Store resources as quilts to Walrus
   *
   * @param resources - Resources to store
   * @param epochs - Epoch specification
   * @param options - Storage options
   * @returns Resources with blob info filled in
   */
  async storeQuilts(
    resources: ResourceDescriptor[],
    epochs: EpochSpec,
    options?: Omit<StoreQuiltsOptions, 'epochs'>
  ): Promise<ResourceDescriptor[]> {
    const epochCount = epochs.epochs === 'max' ? 200 : (epochs.epochs ?? 5);
    return storeQuilts(resources, this.network, {
      ...options,
      epochs: epochCount,
      deletable: !epochs.permanent,
    });
  }

  /**
   * Compute diff between local and remote site data
   *
   * @param local - Local site data
   * @param remote - Remote site data (or null for new site)
   * @returns Diff summary and operations
   */
  computeDiff(local: SiteData, remote: SiteData | null): SiteDataDiff {
    const resourceOps: ResourceOp[] = [];
    const routeOps: RouteOp[] = [];
    let bytesToUpload = 0;

    // Compare resources
    const localPaths = new Set(local.resources.keys());
    const remotePaths = remote ? new Set(remote.resources.keys()) : new Set<string>();

    // Find created and unchanged resources
    for (const [path, resource] of local.resources) {
      if (!remotePaths.has(path)) {
        resourceOps.push({ type: 'created', resource });
        bytesToUpload += resource.unencodedSize;
      } else {
        const remoteResource = remote!.resources.get(path)!;
        if (resource.blobHashLe === remoteResource.blobHashLe) {
          resourceOps.push({ type: 'unchanged', resource });
        } else {
          // Changed - delete old and create new
          resourceOps.push({ type: 'deleted', path, blobId: remoteResource.blobIdU256 ?? 0n });
          resourceOps.push({ type: 'created', resource });
          bytesToUpload += resource.unencodedSize;
        }
      }
    }

    // Find deleted resources
    if (remote) {
      for (const [path, resource] of remote.resources) {
        if (!localPaths.has(path)) {
          resourceOps.push({ type: 'deleted', path, blobId: resource.blobIdU256 ?? 0n });
        }
      }
    }

    // Compare routes
    const localRoutes = new Set(local.routes.keys());
    const remoteRoutes = remote ? new Set(remote.routes.keys()) : new Set<string>();

    // Find added and modified routes
    for (const [pattern, target] of local.routes) {
      if (!remoteRoutes.has(pattern)) {
        routeOps.push({ type: 'added', pattern, target });
      } else {
        const remoteTarget = remote!.routes.get(pattern)!;
        if (target !== remoteTarget) {
          routeOps.push({ type: 'modified', pattern, oldTarget: remoteTarget, newTarget: target });
        }
      }
    }

    // Find removed routes
    if (remote) {
      for (const pattern of remote.routes.keys()) {
        if (!localRoutes.has(pattern)) {
          routeOps.push({ type: 'removed', pattern });
        }
      }
    }

    // Check metadata changes
    const metadataChanged = JSON.stringify(local.metadata) !== JSON.stringify(remote?.metadata);
    const nameChanged = local.name !== remote?.name;

    const summary: DiffSummary = {
      resourcesCreated: resourceOps.filter((op) => op.type === 'created').length,
      resourcesDeleted: resourceOps.filter((op) => op.type === 'deleted').length,
      resourcesUnchanged: resourceOps.filter((op) => op.type === 'unchanged').length,
      routesAdded: routeOps.filter((op) => op.type === 'added').length,
      routesRemoved: routeOps.filter((op) => op.type === 'removed').length,
      metadataChanged,
      nameChanged,
      bytesToUpload,
    };

    return {
      summary,
      resourceOps,
      routeOps,
      newMetadata: metadataChanged ? local.metadata : undefined,
      newName: nameChanged ? local.name : undefined,
    };
  }

  /**
   * Build transactions for a diff
   *
   * @param diff - Site diff
   * @param options - Transaction options
   * @returns Built transactions
   */
  async buildTransactions(
    diff: SiteDataDiff,
    options: {
      siteId?: string;
      siteName: string;
      senderAddress: string;
      metadata?: Metadata;
      gasBudget?: bigint;
    }
  ): Promise<BuiltTransactions> {
    const { siteId, siteName, senderAddress, metadata, gasBudget } = options;

    if (siteId) {
      // Update existing site
      return buildUpdateSiteTransaction({
        packageId: this.network.packageId,
        siteObjectId: siteId,
        diff,
        gasBudget,
      });
    } else {
      // Create new site
      const createdResources = diff.resourceOps
        .filter((op): op is Extract<ResourceOp, { type: 'created' }> => op.type === 'created')
        .map((op) => op.resource);

      return buildCreateSiteTransaction({
        packageId: this.network.packageId,
        siteName,
        metadata,
        resources: createdResources,
        senderAddress,
        gasBudget,
      });
    }
  }

  /**
   * Publish a site (create or update)
   *
   * @param options - Publish options
   * @returns Publish result
   */
  async publishSite(options: PublishOptions): Promise<PublishResult> {
    if (!this.wallet) {
      throw new Error('Wallet not configured');
    }

    const { dir, siteName, siteObjectId, epochs, gasBudget, dryRun } = options;

    // Load config
    const { config } = await this.loadWsResources(options.wsResourcesPath, dir);

    // Build resource index
    const indexResult = await this.buildResourceIndex(dir, config ?? undefined);

    // Determine site name
    const finalSiteName = siteName ?? indexResult.siteName;

    // Determine if update or create
    const existingObjectId = siteObjectId ?? config?.objectId;

    // Store quilts (unless dry run)
    if (!dryRun) {
      await this.storeQuilts(indexResult.resources, epochs, {
        skipQuilts: false,
      });
    }

    // Build local site data
    const localSiteData: SiteData = {
      name: finalSiteName,
      metadata: indexResult.metadata,
      resources: new Map(indexResult.resources.map((r) => [r.path, r])),
      routes: new Map(Object.entries(config?.routes ?? {})),
    };

    // Compute diff (no remote site for create)
    const diff = this.computeDiff(localSiteData, existingObjectId ? null : null);

    // Get sender address
    const senderAddress = await this.wallet.getAddress();

    // Build transactions
    const { transactions } = await this.buildTransactions(diff, {
      siteId: existingObjectId,
      siteName: finalSiteName,
      senderAddress,
      metadata: indexResult.metadata,
      gasBudget,
    });

    if (dryRun) {
      // Return estimate without executing
      return {
        siteObjectId: existingObjectId ?? '',
        base36Id: existingObjectId ? objectIdToBase36(existingObjectId) : '',
        siteUrl: existingObjectId
          ? `https://${objectIdToBase36(existingObjectId)}.${this.network.portalDomain}`
          : '',
        summary: diff.summary,
        txDigests: [],
        storedBlobs: [],
        dryRun: true,
      };
    }

    // Execute transactions
    const txDigests: string[] = [];
    let createdObjectId = existingObjectId;

    for (const tx of transactions) {
      const result = await this.wallet.signAndExecuteTransaction(tx);
      txDigests.push(result.digest);

      // Get created object ID from first transaction if creating
      if (!existingObjectId && result.effects?.created?.length) {
        createdObjectId = result.effects.created[0].reference.objectId;
      }
    }

    const finalObjectId = createdObjectId ?? '';
    const base36Id = finalObjectId ? objectIdToBase36(finalObjectId) : '';

    return {
      siteObjectId: finalObjectId,
      base36Id,
      siteUrl: `https://${base36Id}.${this.network.portalDomain}`,
      summary: diff.summary,
      txDigests,
      storedBlobs: indexResult.resources.map((r) => r.blobIdU256?.toString() ?? ''),
    };
  }

  /**
   * Update specific resources in a site
   *
   * @param options - Update options
   * @returns Update result
   */
  async updateResources(
    options: PublishOptions & {
      resources: Array<{ filePath: string; sitePath: string }>;
    }
  ): Promise<PublishResult> {
    if (!this.wallet) {
      throw new Error('Wallet not configured');
    }

    const { siteObjectId, resources: resourcePaths, epochs, gasBudget, dryRun } = options;

    if (!siteObjectId) {
      throw new Error('Site object ID required for update');
    }

    // Build resource descriptors from file paths
    const { readFile } = await import('node:fs/promises');
    const { computeBlobHashLe } = await import('../utils/hash.js');
    const { getContentType } = await import('./content-types.js');

    const resources: ResourceDescriptor[] = await Promise.all(
      resourcePaths.map(async ({ filePath, sitePath }) => {
        const content = await readFile(filePath);
        const contentType = getContentType(sitePath);
        return {
          path: sitePath.startsWith('/') ? sitePath : '/' + sitePath,
          fullPath: filePath,
          headers: {
            'content-type': contentType,
            'content-encoding': 'identity',
          },
          contentType,
          blobHashLe: computeBlobHashLe(content),
          unencodedSize: content.length,
        };
      })
    );

    // Store quilts (unless dry run)
    if (!dryRun) {
      await this.storeQuilts(resources, epochs);
    }

    // Build diff for just these resources
    const diff: SiteDataDiff = {
      summary: {
        resourcesCreated: resources.length,
        resourcesDeleted: resources.length, // Assuming replacement
        resourcesUnchanged: 0,
        routesAdded: 0,
        routesRemoved: 0,
        metadataChanged: false,
        nameChanged: false,
        bytesToUpload: resources.reduce((sum, r) => sum + r.unencodedSize, 0),
      },
      resourceOps: [
        // Delete existing resources
        ...resources.map((r) => ({
          type: 'deleted' as const,
          path: r.path,
          blobId: 0n,
        })),
        // Create new resources
        ...resources.map((r) => ({
          type: 'created' as const,
          resource: r,
        })),
      ],
      routeOps: [],
    };

    // Get sender address
    const senderAddress = await this.wallet.getAddress();

    // Build transactions
    const { transactions } = await this.buildTransactions(diff, {
      siteId: siteObjectId,
      siteName: '', // Not needed for update
      senderAddress,
      gasBudget,
    });

    if (dryRun) {
      const base36Id = objectIdToBase36(siteObjectId);
      return {
        siteObjectId,
        base36Id,
        siteUrl: `https://${base36Id}.${this.network.portalDomain}`,
        summary: diff.summary,
        txDigests: [],
        storedBlobs: [],
        dryRun: true,
      };
    }

    // Execute transactions
    const txDigests: string[] = [];
    for (const tx of transactions) {
      const result = await this.wallet.signAndExecuteTransaction(tx);
      txDigests.push(result.digest);
    }

    const base36Id = objectIdToBase36(siteObjectId);

    return {
      siteObjectId,
      base36Id,
      siteUrl: `https://${base36Id}.${this.network.portalDomain}`,
      summary: diff.summary,
      txDigests,
      storedBlobs: resources.map((r) => r.blobIdU256?.toString() ?? ''),
    };
  }

  /**
   * Destroy a site
   *
   * @param options - Destroy options
   * @returns Destroy result
   */
  async destroySite(options: {
    siteObjectId: string;
    resourcePaths?: string[];
    routePatterns?: string[];
    gasBudget?: bigint;
  }): Promise<{ txDigests: string[]; deletedBlobs: string[] }> {
    if (!this.wallet) {
      throw new Error('Wallet not configured');
    }

    const { siteObjectId, resourcePaths, routePatterns, gasBudget } = options;

    const tx = buildDestroySiteTransaction({
      packageId: this.network.packageId,
      siteObjectId,
      resourcePaths,
      routePatterns,
      gasBudget,
    });

    const result = await this.wallet.signAndExecuteTransaction(tx);

    return {
      txDigests: [result.digest],
      deletedBlobs: [], // Would need to track blob IDs separately
    };
  }

  /**
   * Convert object ID to base36 for URL
   *
   * @param objectId - Hex object ID
   * @returns Base36 encoded ID
   */
  convertIdToBase36(objectId: string): string {
    return objectIdToBase36(objectId);
  }

  /**
   * Get site URL from object ID
   *
   * @param objectId - Site object ID
   * @returns Full site URL
   */
  getSiteUrl(objectId: string): string {
    const base36 = objectIdToBase36(objectId);
    return `https://${base36}.${this.network.portalDomain}`;
  }
}
