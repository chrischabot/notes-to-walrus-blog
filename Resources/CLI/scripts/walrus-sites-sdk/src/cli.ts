/**
 * CLI command dispatcher for Walrus Sites SDK
 *
 * Commands are invoked from Swift via JSON stdin/stdout:
 * - Input: JSON via stdin or --params argument
 * - Progress: JSON lines to stderr
 * - Output: JSON result to stdout
 */

import { readFileSync } from 'node:fs';
import { PortalSDK } from './portal/portal-sdk.js';
import { buildResourceIndex } from './publisher/resource-index.js';
import { loadWsResources } from './publisher/ws-resources.js';
import { storeQuilts } from './publisher/quilt.js';
import { objectIdToBase36, base36ToObjectId } from './utils/base36.js';
import { computeBlobHashLe } from './utils/hash.js';
import { NETWORKS, type NetworkConfig, type NetworkType } from './types/network.js';
import {
  buildCreateSiteTransaction,
  buildUpdateSiteTransaction,
  buildDestroySiteTransaction,
} from './sui/transaction-builder.js';

/**
 * CLI input structure
 */
interface CLIInput {
  command: string;
  params: Record<string, unknown>;
}

/**
 * CLI output structure
 */
interface CLIOutput {
  success: boolean;
  data?: unknown;
  error?: {
    code: string;
    message: string;
    stack?: string;
  };
}

/**
 * Report progress to stderr (for Swift to parse)
 */
export function reportProgress(event: {
  phase: string;
  file?: string;
  bytes?: number;
  totalBytes?: number;
  fileIndex?: number;
  totalFiles?: number;
  message?: string;
}): void {
  console.error(JSON.stringify({ type: 'progress', ...event }));
}

/**
 * Parse CLI input from args or stdin
 */
function parseInput(): CLIInput {
  const args = process.argv.slice(2);

  if (args.length === 0) {
    throw new Error('Usage: walrus-sites-sdk <command> [--params <json>]');
  }

  const command = args[0];
  let params: Record<string, unknown> = {};

  // Check for --params argument
  const paramsIndex = args.indexOf('--params');
  if (paramsIndex !== -1 && args[paramsIndex + 1]) {
    params = JSON.parse(args[paramsIndex + 1]);
  } else {
    // Try reading from stdin
    try {
      const stdin = readFileSync(0, 'utf-8');
      if (stdin.trim()) {
        params = JSON.parse(stdin);
      }
    } catch {
      // No stdin input
    }
  }

  return { command, params };
}

/**
 * Get network config from params
 */
function getNetwork(params: Record<string, unknown>): NetworkConfig {
  const networkType = (params.network as NetworkType) ?? 'testnet';
  if (params.networkConfig) {
    return params.networkConfig as NetworkConfig;
  }
  return NETWORKS[networkType];
}

/**
 * Command handlers
 */
const commands: Record<string, (params: Record<string, unknown>) => Promise<unknown>> = {
  // ============================================
  // Publisher commands
  // ============================================

  /**
   * Build resource index from a directory
   * Input: { dir: string, wsResourcesPath?: string, listDirectory?: boolean, network?: NetworkType }
   * Output: { siteName, metadata, objectId, resources, totalSize, fileCount }
   */
  'build-index': async (params) => {
    const dir = params.dir as string;
    if (!dir) throw new Error('Missing required param: dir');

    const config = params.wsResourcesPath
      ? await loadWsResources(params.wsResourcesPath as string)
      : await loadWsResources(dir);

    const result = await buildResourceIndex(dir, {
      config: config ?? undefined,
      listDirectory: params.listDirectory as boolean,
    });

    return {
      siteName: result.siteName,
      metadata: result.metadata,
      objectId: result.objectId,
      resources: result.resources.map((r) => ({
        path: r.path,
        fullPath: r.fullPath,
        contentType: r.contentType,
        size: r.unencodedSize,
        blobHashLe: r.blobHashLe.toString(),
      })),
      totalSize: result.totalSize,
      fileCount: result.fileCount,
    };
  },

  /**
   * Store resources as quilts to Walrus
   * Input: { dir: string, epochs?: number, permanent?: boolean, skipQuilts?: boolean, network?: NetworkType }
   * Output: { resources: [{ path, blobId, blobIdU256, quiltPatchId? }] }
   */
  'store-quilts': async (params) => {
    const dir = params.dir as string;
    if (!dir) throw new Error('Missing required param: dir');

    const network = getNetwork(params);
    const config = await loadWsResources(dir);
    const index = await buildResourceIndex(dir, { config: config ?? undefined });

    reportProgress({ phase: 'uploading', message: `Storing ${index.fileCount} files...` });

    const resources = await storeQuilts(index.resources, network, {
      epochs: (params.epochs as number) ?? 5,
      deletable: !(params.permanent as boolean),
      skipQuilts: params.skipQuilts as boolean,
    });

    return {
      resources: resources.map((r) => ({
        path: r.path,
        blobIdU256: r.blobIdU256?.toString(),
        quiltPatchId: r.quiltPatchInternalIdHex,
        blobHashLe: r.blobHashLe.toString(),
      })),
    };
  },

  /**
   * Build create site transaction
   * Input: { resources, siteName, metadata?, senderAddress, network?, gasBudget? }
   * Output: { transactionBytes: string (base64 serialized) }
   */
  'build-create-tx': async (params) => {
    const resources = params.resources as Array<{
      path: string;
      blobIdU256: string;
      blobHashLe: string;
      contentType: string;
      quiltPatchId?: string;
    }>;
    const siteName = params.siteName as string;
    const senderAddress = params.senderAddress as string;

    if (!resources || !siteName || !senderAddress) {
      throw new Error('Missing required params: resources, siteName, senderAddress');
    }

    const network = getNetwork(params);

    const { transactions } = buildCreateSiteTransaction({
      packageId: network.packageId,
      siteName,
      metadata: params.metadata as any,
      resources: resources.map((r) => ({
        path: r.path,
        fullPath: '',
        headers: { 'content-type': r.contentType, 'content-encoding': 'identity' },
        contentType: r.contentType,
        blobHashLe: BigInt(r.blobHashLe),
        blobIdU256: BigInt(r.blobIdU256),
        quiltPatchInternalIdHex: r.quiltPatchId,
        unencodedSize: 0,
      })),
      senderAddress,
      gasBudget: params.gasBudget ? BigInt(params.gasBudget as string) : undefined,
    });

    // Serialize transaction to bytes
    const txBytes = await transactions[0].build();
    return {
      transactionBytes: Buffer.from(txBytes).toString('base64'),
      transactionCount: transactions.length,
    };
  },

  /**
   * Build update site transaction
   * Input: { siteObjectId, resourceOps, routeOps?, newMetadata?, newName?, network?, gasBudget? }
   * Output: { transactionBytes: string[] (base64 serialized) }
   */
  'build-update-tx': async (params) => {
    const siteObjectId = params.siteObjectId as string;
    if (!siteObjectId) throw new Error('Missing required param: siteObjectId');

    const network = getNetwork(params);

    const { transactions } = buildUpdateSiteTransaction({
      packageId: network.packageId,
      siteObjectId,
      diff: {
        summary: {
          resourcesCreated: 0,
          resourcesDeleted: 0,
          resourcesUnchanged: 0,
          routesAdded: 0,
          routesRemoved: 0,
          metadataChanged: !!params.newMetadata,
          nameChanged: !!params.newName,
          bytesToUpload: 0,
        },
        resourceOps: (params.resourceOps as any[]) ?? [],
        routeOps: (params.routeOps as any[]) ?? [],
        newMetadata: params.newMetadata as any,
        newName: params.newName as string,
      },
      gasBudget: params.gasBudget ? BigInt(params.gasBudget as string) : undefined,
    });

    const txBytesArray = await Promise.all(
      transactions.map(async (tx) => Buffer.from(await tx.build()).toString('base64'))
    );

    return {
      transactionBytes: txBytesArray,
      transactionCount: transactions.length,
    };
  },

  /**
   * Build destroy site transaction
   * Input: { siteObjectId, resourcePaths?, routePatterns?, network?, gasBudget? }
   * Output: { transactionBytes: string (base64 serialized) }
   */
  'build-destroy-tx': async (params) => {
    const siteObjectId = params.siteObjectId as string;
    if (!siteObjectId) throw new Error('Missing required param: siteObjectId');

    const network = getNetwork(params);

    const tx = buildDestroySiteTransaction({
      packageId: network.packageId,
      siteObjectId,
      resourcePaths: params.resourcePaths as string[],
      routePatterns: params.routePatterns as string[],
      gasBudget: params.gasBudget ? BigInt(params.gasBudget as string) : undefined,
    });

    const txBytes = await tx.build();
    return {
      transactionBytes: Buffer.from(txBytes).toString('base64'),
    };
  },

  /**
   * Estimate storage cost (dry run)
   * Input: { dir: string, epochs?: number, network?: NetworkType }
   * Output: { fileCount, totalBytes, estimatedWalCost, transactionCount }
   */
  'estimate-cost': async (params) => {
    const dir = params.dir as string;
    if (!dir) throw new Error('Missing required param: dir');

    const config = await loadWsResources(dir);
    const index = await buildResourceIndex(dir, { config: config ?? undefined });

    // Rough estimate: 0.5 WAL per MB per epoch
    const epochs = (params.epochs as number) ?? 5;
    const sizeInMb = index.totalSize / (1024 * 1024);
    const estimatedWal = sizeInMb * 0.5 * epochs;

    return {
      fileCount: index.fileCount,
      totalBytes: index.totalSize,
      estimatedWalCost: estimatedWal.toFixed(4),
      transactionCount: Math.ceil(index.fileCount / 150),
      epochs,
    };
  },

  // ============================================
  // Portal commands
  // ============================================

  /**
   * Resolve a domain to site object ID
   * Input: { subdomain: string, network?: NetworkType }
   * Output: { objectId: string, resolvedFrom: string } or { error: { status, message } }
   */
  'resolve-domain': async (params) => {
    const subdomain = params.subdomain as string;
    if (!subdomain) throw new Error('Missing required param: subdomain');

    const network = getNetwork(params);
    const portal = new PortalSDK({ network });

    const result = await portal.resolveSubdomain(subdomain);
    if (typeof result === 'object' && 'status' in result) {
      return { error: result };
    }
    return {
      objectId: result,
      resolvedFrom: /^[0-9a-z]+$/.test(subdomain) && subdomain.length >= 40 ? 'b36' : 'suins',
    };
  },

  /**
   * Fetch routes for a site
   * Input: { objectId: string, network?: NetworkType }
   * Output: { routes: { pattern: string, target: string }[] }
   */
  'fetch-routes': async (params) => {
    const objectId = params.objectId as string;
    if (!objectId) throw new Error('Missing required param: objectId');

    const network = getNetwork(params);
    const portal = new PortalSDK({ network });

    const routes = await portal.fetchRoutes(objectId);
    return {
      routes: routes
        ? Array.from(routes.entries()).map(([pattern, target]) => ({ pattern, target }))
        : [],
    };
  },

  // ============================================
  // Utility commands
  // ============================================

  /**
   * Convert between hex and base36 object IDs
   * Input: { hex?: string, base36?: string }
   * Output: { hex: string, base36: string }
   */
  convert: async (params) => {
    if (params.hex) {
      const hex = params.hex as string;
      const base36 = objectIdToBase36(hex);
      return { hex, base36 };
    }
    if (params.base36) {
      const base36 = params.base36 as string;
      const hex = base36ToObjectId(base36);
      return { hex, base36 };
    }
    throw new Error('Missing required param: hex or base36');
  },

  /**
   * Compute blob hash for content
   * Input: { content: string (base64) } or { filePath: string }
   * Output: { hashLe: string, hashLeHex: string }
   */
  'compute-hash': async (params) => {
    let content: Uint8Array;

    if (params.content) {
      content = Buffer.from(params.content as string, 'base64');
    } else if (params.filePath) {
      content = readFileSync(params.filePath as string);
    } else {
      throw new Error('Missing required param: content or filePath');
    }

    const hashLe = computeBlobHashLe(content);
    return {
      hashLe: hashLe.toString(),
      hashLeHex: '0x' + hashLe.toString(16).padStart(64, '0'),
    };
  },

  /**
   * Get site URL from object ID
   * Input: { objectId: string, network?: NetworkType }
   * Output: { url: string, base36: string }
   */
  'get-site-url': async (params) => {
    const objectId = params.objectId as string;
    if (!objectId) throw new Error('Missing required param: objectId');

    const network = getNetwork(params);
    const base36 = objectIdToBase36(objectId);
    return {
      url: `https://${base36}.${network.portalDomain}`,
      base36,
      portalDomain: network.portalDomain,
    };
  },

  /**
   * Get network configuration
   * Input: { network?: NetworkType }
   * Output: NetworkConfig
   */
  'get-network': async (params) => {
    return getNetwork(params);
  },

  /**
   * Test/ping command
   * Input: any
   * Output: { pong: true, params }
   */
  ping: async (params) => {
    return { pong: true, timestamp: Date.now(), params };
  },

  /**
   * List available commands
   * Input: none
   * Output: { commands: string[] }
   */
  help: async () => {
    return {
      commands: Object.keys(commands),
      usage: 'walrus-sites-sdk <command> --params <json>',
    };
  },
};

/**
 * Run CLI
 */
export async function runCli(): Promise<void> {
  const input = parseInput();

  const handler = commands[input.command];
  if (!handler) {
    const output: CLIOutput = {
      success: false,
      error: {
        code: 'UNKNOWN_COMMAND',
        message: `Unknown command: ${input.command}. Available: ${Object.keys(commands).join(', ')}`,
      },
    };
    console.log(JSON.stringify(output, null, 2));
    process.exit(1);
  }

  try {
    const result = await handler(input.params);
    const output: CLIOutput = {
      success: true,
      data: result,
    };
    console.log(JSON.stringify(output, null, 2));
  } catch (error) {
    const output: CLIOutput = {
      success: false,
      error: {
        code: 'COMMAND_FAILED',
        message: error instanceof Error ? error.message : String(error),
        stack: error instanceof Error ? error.stack : undefined,
      },
    };
    console.log(JSON.stringify(output, null, 2));
    process.exit(1);
  }
}
