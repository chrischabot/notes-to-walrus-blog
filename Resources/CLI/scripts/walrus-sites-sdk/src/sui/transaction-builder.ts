/**
 * Transaction builder for Walrus Sites operations
 *
 * Builds Programmable Transaction Blocks (PTBs) for creating, updating,
 * and destroying sites on Sui.
 */

import { Transaction } from '@mysten/sui/transactions';
import type { ResourceDescriptor, Metadata, SiteDataDiff, ResourceOp, RouteOp } from '../types/index.js';
import { encodePatchIdForHeader } from '../publisher/quilt.js';

/**
 * Maximum Move calls per PTB
 */
export const MAX_MOVE_CALLS_PER_PTB = 1000;

/**
 * Move calls required per resource (conservative estimate)
 * - new_range_option: 1
 * - new_resource: 1
 * - add_header (content-type): 1
 * - add_header (content-encoding): 1
 * - add_header (quilt patch id, optional): 1
 * - add_resource: 1
 */
export const MOVE_CALLS_PER_RESOURCE = 6;

/**
 * Move calls reserved for site creation/metadata/transfer
 */
export const RESERVED_MOVE_CALLS = 10;

/**
 * Maximum resources per transaction
 */
export const MAX_RESOURCES_PER_TX = Math.floor(
  (MAX_MOVE_CALLS_PER_PTB - RESERVED_MOVE_CALLS) / MOVE_CALLS_PER_RESOURCE
);

/**
 * Options for building create site transaction
 */
export interface CreateSiteOptions {
  /** Package ID for walrus sites */
  packageId: string;
  /** Site name */
  siteName: string;
  /** Site metadata */
  metadata?: Metadata;
  /** Resources to add */
  resources: ResourceDescriptor[];
  /** Sender address (for transfer) */
  senderAddress: string;
  /** Gas budget (optional) */
  gasBudget?: bigint;
}

/**
 * Options for building update site transaction
 */
export interface UpdateSiteOptions {
  /** Package ID for walrus sites */
  packageId: string;
  /** Existing site object ID */
  siteObjectId: string;
  /** Diff to apply */
  diff: SiteDataDiff;
  /** Gas budget (optional) */
  gasBudget?: bigint;
}

/**
 * Options for building destroy site transaction
 */
export interface DestroySiteOptions {
  /** Package ID for walrus sites */
  packageId: string;
  /** Site object ID to destroy */
  siteObjectId: string;
  /** Resource paths to remove before burning */
  resourcePaths?: string[];
  /** Route patterns to remove before burning */
  routePatterns?: string[];
  /** Gas budget (optional) */
  gasBudget?: bigint;
}

/**
 * Result of building transactions
 */
export interface BuiltTransactions {
  /** Array of PTBs to execute */
  transactions: Transaction[];
  /** Total Move calls */
  totalMoveCalls: number;
  /** Resources per transaction */
  resourcesPerTx: number[];
}

/**
 * Build transaction to create a new site
 *
 * Note: For create operations, all resources are added in a single transaction
 * since we don't have the site ID until after execution. For sites with more
 * resources than fit in one transaction, create the site first with some
 * resources, then use updateSite to add the rest.
 *
 * @param options - Create site options
 * @returns Built transaction(s)
 */
export function buildCreateSiteTransaction(options: CreateSiteOptions): BuiltTransactions {
  const { packageId, siteName, metadata, resources, senderAddress, gasBudget } = options;

  const tx = new Transaction();
  let moveCalls = 0;

  // Create metadata
  const metadataResult = tx.moveCall({
    target: `${packageId}::metadata::new_metadata`,
    arguments: [
      tx.pure.option('string', metadata?.link ?? null),
      tx.pure.option('string', metadata?.imageUrl ?? null),
      tx.pure.option('string', metadata?.description ?? null),
      tx.pure.option('string', metadata?.projectUrl ?? null),
      tx.pure.option('string', metadata?.creator ?? null),
    ],
  });
  moveCalls++;

  // Create site
  const site = tx.moveCall({
    target: `${packageId}::site::new_site`,
    arguments: [tx.pure.string(siteName), metadataResult],
  });
  moveCalls++;

  // Add all resources to the site
  moveCalls += addResourcesToTransaction(tx, packageId, site, resources);

  // Transfer site to sender
  tx.transferObjects([site], senderAddress);
  moveCalls++;

  if (gasBudget) {
    tx.setGasBudget(gasBudget);
  }

  return {
    transactions: [tx],
    totalMoveCalls: moveCalls,
    resourcesPerTx: [resources.length],
  };
}

/**
 * Build transaction to update an existing site
 *
 * @param options - Update site options
 * @returns Built transaction(s)
 */
export function buildUpdateSiteTransaction(options: UpdateSiteOptions): BuiltTransactions {
  const { packageId, siteObjectId, diff, gasBudget } = options;

  const transactions: Transaction[] = [];
  const resourcesPerTx: number[] = [];
  let totalMoveCalls = 0;

  // Process resource operations
  const createdResources = diff.resourceOps
    .filter((op): op is Extract<ResourceOp, { type: 'created' }> => op.type === 'created')
    .map((op) => op.resource);

  const deletedPaths = diff.resourceOps
    .filter((op): op is Extract<ResourceOp, { type: 'deleted' }> => op.type === 'deleted')
    .map((op) => op.path);

  // Process route operations
  const addedRoutes = diff.routeOps
    .filter((op): op is Extract<RouteOp, { type: 'added' }> => op.type === 'added');

  const removedRoutes = diff.routeOps
    .filter((op): op is Extract<RouteOp, { type: 'removed' }> => op.type === 'removed')
    .map((op) => op.pattern);

  const modifiedRoutes = diff.routeOps
    .filter((op): op is Extract<RouteOp, { type: 'modified' }> => op.type === 'modified');

  // Build transactions for deletions first
  if (deletedPaths.length > 0 || removedRoutes.length > 0) {
    const deleteTx = new Transaction();
    let moveCalls = 0;

    // Remove resources
    for (const path of deletedPaths) {
      deleteTx.moveCall({
        target: `${packageId}::site::remove_resource`,
        arguments: [
          deleteTx.object(siteObjectId),
          deleteTx.pure.string(path),
        ],
      });
      moveCalls++;
    }

    // Remove routes
    for (const pattern of removedRoutes) {
      deleteTx.moveCall({
        target: `${packageId}::site::remove_route`,
        arguments: [
          deleteTx.object(siteObjectId),
          deleteTx.pure.string(pattern),
        ],
      });
      moveCalls++;
    }

    if (gasBudget) {
      deleteTx.setGasBudget(gasBudget);
    }

    transactions.push(deleteTx);
    resourcesPerTx.push(0);
    totalMoveCalls += moveCalls;
  }

  // Build transactions for additions
  if (createdResources.length > 0) {
    const batches = splitIntoBatches(createdResources, MAX_RESOURCES_PER_TX);

    for (const batch of batches) {
      const addTx = new Transaction();
      let moveCalls = 0;

      moveCalls += addResourceBatchToExistingSite(addTx, packageId, siteObjectId, batch);

      if (gasBudget) {
        addTx.setGasBudget(gasBudget);
      }

      transactions.push(addTx);
      resourcesPerTx.push(batch.length);
      totalMoveCalls += moveCalls;
    }
  }

  // Build transaction for route additions/modifications
  if (addedRoutes.length > 0 || modifiedRoutes.length > 0) {
    const routeTx = new Transaction();
    let moveCalls = 0;

    // Add new routes
    for (const route of addedRoutes) {
      routeTx.moveCall({
        target: `${packageId}::site::add_route`,
        arguments: [
          routeTx.object(siteObjectId),
          routeTx.pure.string(route.pattern),
          routeTx.pure.string(route.target),
        ],
      });
      moveCalls++;
    }

    // Modify existing routes (remove + add)
    for (const route of modifiedRoutes) {
      routeTx.moveCall({
        target: `${packageId}::site::remove_route`,
        arguments: [
          routeTx.object(siteObjectId),
          routeTx.pure.string(route.pattern),
        ],
      });
      moveCalls++;

      routeTx.moveCall({
        target: `${packageId}::site::add_route`,
        arguments: [
          routeTx.object(siteObjectId),
          routeTx.pure.string(route.pattern),
          routeTx.pure.string(route.newTarget),
        ],
      });
      moveCalls++;
    }

    if (gasBudget) {
      routeTx.setGasBudget(gasBudget);
    }

    transactions.push(routeTx);
    resourcesPerTx.push(0);
    totalMoveCalls += moveCalls;
  }

  // Build transaction for metadata/name changes
  if (diff.newMetadata || diff.newName) {
    const metaTx = new Transaction();
    let moveCalls = 0;

    if (diff.newName) {
      metaTx.moveCall({
        target: `${packageId}::site::set_name`,
        arguments: [
          metaTx.object(siteObjectId),
          metaTx.pure.string(diff.newName),
        ],
      });
      moveCalls++;
    }

    if (diff.newMetadata) {
      // Update metadata fields
      const fields: Array<[keyof Metadata, string]> = [
        ['link', 'set_link'],
        ['imageUrl', 'set_image_url'],
        ['description', 'set_description'],
        ['projectUrl', 'set_project_url'],
        ['creator', 'set_creator'],
      ];

      for (const [field, method] of fields) {
        if (diff.newMetadata[field] !== undefined) {
          metaTx.moveCall({
            target: `${packageId}::metadata::${method}`,
            arguments: [
              metaTx.object(siteObjectId),
              metaTx.pure.option('string', diff.newMetadata[field] ?? null),
            ],
          });
          moveCalls++;
        }
      }
    }

    if (gasBudget) {
      metaTx.setGasBudget(gasBudget);
    }

    transactions.push(metaTx);
    resourcesPerTx.push(0);
    totalMoveCalls += moveCalls;
  }

  return { transactions, totalMoveCalls, resourcesPerTx };
}

/**
 * Build transaction to destroy a site
 *
 * @param options - Destroy site options
 * @returns Built transaction
 */
export function buildDestroySiteTransaction(options: DestroySiteOptions): Transaction {
  const { packageId, siteObjectId, resourcePaths = [], routePatterns = [], gasBudget } = options;

  const tx = new Transaction();

  // Remove all resources first
  for (const path of resourcePaths) {
    tx.moveCall({
      target: `${packageId}::site::remove_resource`,
      arguments: [tx.object(siteObjectId), tx.pure.string(path)],
    });
  }

  // Remove all routes
  for (const pattern of routePatterns) {
    tx.moveCall({
      target: `${packageId}::site::remove_route`,
      arguments: [tx.object(siteObjectId), tx.pure.string(pattern)],
    });
  }

  // Burn the site
  tx.moveCall({
    target: `${packageId}::site::burn`,
    arguments: [tx.object(siteObjectId)],
  });

  if (gasBudget) {
    tx.setGasBudget(gasBudget);
  }

  return tx;
}

/**
 * Add resources to a transaction for a site object
 *
 * @param tx - Transaction to add to
 * @param packageId - Package ID
 * @param site - Site object reference
 * @param resources - Resources to add
 * @returns Number of Move calls added
 */
function addResourcesToTransaction(
  tx: Transaction,
  packageId: string,
  site: ReturnType<Transaction['moveCall']>,
  resources: ResourceDescriptor[]
): number {
  let moveCalls = 0;

  for (const res of resources) {
    // Create range option (null for no byte range)
    const rangeOpt = tx.moveCall({
      target: `${packageId}::site::new_range_option`,
      arguments: [tx.pure.option('u64', null), tx.pure.option('u64', null)],
    });
    moveCalls++;

    // Create resource
    const resource = tx.moveCall({
      target: `${packageId}::site::new_resource`,
      arguments: [
        tx.pure.string(res.path),
        tx.pure.u256(res.blobIdU256 ?? 0n),
        tx.pure.u256(res.blobHashLe),
        rangeOpt,
      ],
    });
    moveCalls++;

    // Add content-type header
    tx.moveCall({
      target: `${packageId}::site::add_header`,
      arguments: [resource, tx.pure.string('content-type'), tx.pure.string(res.contentType)],
    });
    moveCalls++;

    // Add content-encoding header
    tx.moveCall({
      target: `${packageId}::site::add_header`,
      arguments: [
        resource,
        tx.pure.string('content-encoding'),
        tx.pure.string(res.headers['content-encoding'] ?? 'identity'),
      ],
    });
    moveCalls++;

    // Add quilt patch ID header if present
    if (res.quiltPatchInternalIdHex) {
      tx.moveCall({
        target: `${packageId}::site::add_header`,
        arguments: [
          resource,
          tx.pure.string('x-wal-quilt-patch-internal-id'),
          tx.pure.string(encodePatchIdForHeader(res.quiltPatchInternalIdHex)),
        ],
      });
      moveCalls++;
    }

    // Add any additional custom headers
    for (const [key, value] of Object.entries(res.headers)) {
      if (key !== 'content-type' && key !== 'content-encoding') {
        tx.moveCall({
          target: `${packageId}::site::add_header`,
          arguments: [resource, tx.pure.string(key), tx.pure.string(value)],
        });
        moveCalls++;
      }
    }

    // Add resource to site
    tx.moveCall({
      target: `${packageId}::site::add_resource`,
      arguments: [site, resource],
    });
    moveCalls++;
  }

  return moveCalls;
}

/**
 * Add a batch of resources to an existing site
 *
 * @param tx - Transaction to add to
 * @param packageId - Package ID
 * @param siteObjectId - Existing site object ID
 * @param resources - Resources to add
 * @returns Number of Move calls added
 */
function addResourceBatchToExistingSite(
  tx: Transaction,
  packageId: string,
  siteObjectId: string | undefined,
  resources: ResourceDescriptor[]
): number {
  if (!siteObjectId) {
    throw new Error('Site object ID required for adding resources to existing site');
  }

  let moveCalls = 0;

  for (const res of resources) {
    // Create range option
    const rangeOpt = tx.moveCall({
      target: `${packageId}::site::new_range_option`,
      arguments: [tx.pure.option('u64', null), tx.pure.option('u64', null)],
    });
    moveCalls++;

    // Create resource
    const resource = tx.moveCall({
      target: `${packageId}::site::new_resource`,
      arguments: [
        tx.pure.string(res.path),
        tx.pure.u256(res.blobIdU256 ?? 0n),
        tx.pure.u256(res.blobHashLe),
        rangeOpt,
      ],
    });
    moveCalls++;

    // Add headers
    tx.moveCall({
      target: `${packageId}::site::add_header`,
      arguments: [resource, tx.pure.string('content-type'), tx.pure.string(res.contentType)],
    });
    moveCalls++;

    tx.moveCall({
      target: `${packageId}::site::add_header`,
      arguments: [
        resource,
        tx.pure.string('content-encoding'),
        tx.pure.string(res.headers['content-encoding'] ?? 'identity'),
      ],
    });
    moveCalls++;

    // Add quilt patch ID if present
    if (res.quiltPatchInternalIdHex) {
      tx.moveCall({
        target: `${packageId}::site::add_header`,
        arguments: [
          resource,
          tx.pure.string('x-wal-quilt-patch-internal-id'),
          tx.pure.string(encodePatchIdForHeader(res.quiltPatchInternalIdHex)),
        ],
      });
      moveCalls++;
    }

    // Add resource to existing site
    tx.moveCall({
      target: `${packageId}::site::add_resource_to_existing`,
      arguments: [tx.object(siteObjectId), resource],
    });
    moveCalls++;
  }

  return moveCalls;
}

/**
 * Split array into batches of specified size
 */
function splitIntoBatches<T>(items: T[], batchSize: number): T[][] {
  const batches: T[][] = [];
  for (let i = 0; i < items.length; i += batchSize) {
    batches.push(items.slice(i, i + batchSize));
  }
  return batches.length > 0 ? batches : [[]];
}

/**
 * Estimate gas for a transaction
 *
 * @param tx - Transaction to estimate
 * @param moveCalls - Number of Move calls
 * @returns Estimated gas in MIST
 */
export function estimateGas(moveCalls: number): bigint {
  // Base gas + per-call gas
  const BASE_GAS = 1_000_000n;
  const PER_CALL_GAS = 50_000n;
  return BASE_GAS + BigInt(moveCalls) * PER_CALL_GAS;
}

/**
 * Calculate number of transactions needed for resources
 *
 * @param resourceCount - Number of resources
 * @returns Number of transactions needed
 */
export function calculateTransactionCount(resourceCount: number): number {
  return Math.ceil(resourceCount / MAX_RESOURCES_PER_TX);
}
