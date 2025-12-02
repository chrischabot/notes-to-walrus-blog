/**
 * Portal SDK - Resource resolution and fetching for Walrus Sites
 *
 * Handles domain resolution, resource fetching, route matching,
 * and integrity verification.
 */

import type {
  NetworkConfig,
  PortalFetchResult,
  ResolveResult,
  RedirectResponse,
  HttpError,
  Blocklist,
  Allowlist,
} from '../types/index.js';
import { base36ToObjectId, objectIdToBase36 } from '../utils/base36.js';
import { computeBlobHashLe } from '../utils/hash.js';
import { WalrusClient } from '../walrus/WalrusClient.js';

/**
 * Options for the PortalSDK
 */
export interface PortalSDKOptions {
  /** Network configuration */
  network: NetworkConfig;
  /** Optional blocklist */
  blocklist?: Blocklist;
  /** Optional allowlist */
  allowlist?: Allowlist;
  /** SUI GraphQL endpoint */
  suiGraphQlUrl?: string;
}

/**
 * Routes mapping (pattern -> target)
 */
export type Routes = Map<string, string>;

/**
 * RPC selector for load balancing
 */
export interface RpcSelector {
  /** Select an RPC URL */
  selectUrl(): string;
  /** Mark a URL as failed */
  markFailed(url: string): void;
}

/**
 * Default RPC selector (round-robin)
 */
export class DefaultRpcSelector implements RpcSelector {
  private index = 0;
  private failed = new Set<string>();

  constructor(private readonly urls: string[]) {}

  selectUrl(): string {
    const available = this.urls.filter((url) => !this.failed.has(url));
    if (available.length === 0) {
      // Reset failed URLs if all failed
      this.failed.clear();
      return this.urls[0];
    }
    this.index = (this.index + 1) % available.length;
    return available[this.index];
  }

  markFailed(url: string): void {
    this.failed.add(url);
  }
}

/**
 * Portal SDK for serving Walrus Sites
 */
export class PortalSDK {
  private readonly network: NetworkConfig;
  private readonly walrusClient: WalrusClient;
  private readonly blocklist?: Blocklist;
  private readonly allowlist?: Allowlist;
  private readonly suiGraphQlUrl: string;

  constructor(options: PortalSDKOptions) {
    this.network = options.network;
    this.walrusClient = new WalrusClient(options.network);
    this.blocklist = options.blocklist;
    this.allowlist = options.allowlist;
    this.suiGraphQlUrl =
      options.suiGraphQlUrl ?? options.network.graphQlUrl ?? `${options.network.rpcUrl}/graphql`;
  }

  /**
   * Resolve a subdomain to a site object ID
   *
   * Supports:
   * - Base36-encoded object IDs (e.g., "5d8t4gd5q8x4...")
   * - SuiNS names (e.g., "mysite")
   *
   * @param subdomain - Subdomain to resolve
   * @returns Object ID or error
   */
  async resolveSubdomain(subdomain: string): Promise<string | HttpError> {
    // Check blocklist
    if (this.blocklist?.isBlocked(subdomain)) {
      return { status: 403, message: 'Blocked' };
    }

    // Check allowlist (if set, only allowed subdomains work)
    if (this.allowlist && !this.allowlist.isAllowed(subdomain)) {
      return { status: 403, message: 'Not in allowlist' };
    }

    // Try base36 first (if enabled and looks like base36)
    if (this.network.b36DomainResolutionSupport && this.isBase36(subdomain)) {
      try {
        const objectId = base36ToObjectId(subdomain);
        return objectId;
      } catch {
        // Not valid base36, try SuiNS
      }
    }

    // Try SuiNS resolution
    try {
      const objectId = await this.resolveSuiNS(subdomain);
      if (objectId) {
        return objectId;
      }
    } catch (error) {
      // SuiNS lookup failed
    }

    return { status: 404, message: 'Site not found' };
  }

  /**
   * Resolve a full domain (host + path) to site info
   *
   * @param host - Full hostname
   * @param path - Request path
   * @returns Resolution result
   */
  async resolveDomain(
    host: string,
    _path: string
  ): Promise<ResolveResult | RedirectResponse | HttpError> {
    // Extract subdomain from host
    const portalDomain = this.network.portalDomain;
    if (!host.endsWith(`.${portalDomain}`)) {
      return { status: 404, message: 'Invalid domain' };
    }

    const subdomain = host.slice(0, -(portalDomain.length + 1));

    // Check for hardcoded landing page
    if (subdomain === '' || subdomain === 'www') {
      // Return hardcoded landing page object ID if configured
      if (this.network.landingPageObjectId) {
        return {
          objectId: this.network.landingPageObjectId,
          resolvedFrom: 'hardcoded' as const,
        };
      }
      return { status: 404, message: 'No landing page configured' };
    }

    // Resolve subdomain
    const result = await this.resolveSubdomain(subdomain);
    if (typeof result === 'object' && 'status' in result) {
      return result; // Error
    }

    return {
      objectId: result,
      resolvedFrom: this.isBase36(subdomain) ? ('b36' as const) : ('suins' as const),
    };
  }

  /**
   * Fetch a resource from a site
   *
   * @param objectId - Site object ID
   * @param path - Resource path
   * @returns Fetch result or error
   */
  async fetchResource(objectId: string, path: string): Promise<PortalFetchResult | HttpError> {
    // Normalize path
    const normalizedPath = path.startsWith('/') ? path : '/' + path;

    try {
      // Fetch resource info from Sui
      const resourceInfo = await this.fetchResourceInfo(objectId, normalizedPath);

      if (!resourceInfo) {
        // Try routes
        const routes = await this.fetchRoutes(objectId);
        if (routes) {
          const resolvedPath = this.matchRoute(normalizedPath, routes);
          if (resolvedPath) {
            return this.fetchResource(objectId, resolvedPath);
          }
        }

        // Try 404.html fallback
        const fallbackInfo = await this.fetchResourceInfo(objectId, '/404.html');
        if (fallbackInfo) {
          const content = await this.fetchBlobContent(fallbackInfo);
          return {
            body: content,
            headers: new Headers(fallbackInfo.headers),
            objectId,
            objectVersion: fallbackInfo.version,
            blobOrPatchId: fallbackInfo.blobId,
            is404: true,
          };
        }

        return { status: 404, message: 'Resource not found' };
      }

      // Fetch blob content
      const content = await this.fetchBlobContent(resourceInfo);

      // Verify integrity
      if (!this.verifyIntegrity(content, resourceInfo.blobHashBase64)) {
        return { status: 500, message: 'Integrity check failed' };
      }

      return {
        body: content,
        headers: new Headers(resourceInfo.headers),
        objectId,
        objectVersion: resourceInfo.version,
        blobOrPatchId: resourceInfo.blobId,
      };
    } catch (error) {
      return {
        status: 500,
        message: error instanceof Error ? error.message : 'Unknown error',
      };
    }
  }

  /**
   * Fetch routes for a site
   *
   * @param objectId - Site object ID
   * @returns Routes map or undefined
   */
  async fetchRoutes(objectId: string): Promise<Routes | undefined> {
    try {
      // Query routes dynamic field from Sui
      const query = `
        query GetRoutes($objectId: SuiAddress!) {
          object(address: $objectId) {
            dynamicFields(
              first: 100
            ) {
              nodes {
                name {
                  json
                }
                value {
                  ... on MoveValue {
                    json
                  }
                }
              }
            }
          }
        }
      `;

      const response = await fetch(this.suiGraphQlUrl, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          query,
          variables: { objectId },
        }),
      });

      const result = (await response.json()) as {
        data?: { object?: { dynamicFields?: { nodes?: Array<{ name?: { json?: { route_pattern?: string } }; value?: { json?: { target?: string } } }> } } };
      };
      const nodes = result?.data?.object?.dynamicFields?.nodes ?? [];

      const routes = new Map<string, string>();
      for (const node of nodes) {
        // Check if this is a route field
        if (node.name?.json?.route_pattern) {
          routes.set(node.name.json.route_pattern, node.value?.json?.target ?? '');
        }
      }

      return routes.size > 0 ? routes : undefined;
    } catch {
      return undefined;
    }
  }

  /**
   * Verify blob integrity
   *
   * @param body - Blob content
   * @param blobHashBase64 - Expected hash (base64 of u256 LE)
   * @returns true if valid
   */
  verifyIntegrity(body: ArrayBuffer, blobHashBase64: string): boolean {
    const content = new Uint8Array(body);
    const computedHashLe = computeBlobHashLe(content);

    // Convert computed hash to base64
    const hashBytes = bigintToBytes32(computedHashLe);
    const computedBase64 = Buffer.from(hashBytes).toString('base64');

    return computedBase64 === blobHashBase64;
  }

  /**
   * Convert base36 to hex object ID
   */
  base36ToHex(b36: string): string {
    return base36ToObjectId(b36);
  }

  /**
   * Convert hex to base36
   */
  hexToBase36(hex: string): string {
    return objectIdToBase36(hex);
  }

  // Private methods

  /**
   * Check if a string looks like base36
   */
  private isBase36(str: string): boolean {
    return /^[0-9a-z]+$/.test(str) && str.length >= 40;
  }

  /**
   * Resolve a SuiNS name to object ID
   */
  private async resolveSuiNS(name: string): Promise<string | null> {
    try {
      const query = `
        query ResolveSuiNS($name: String!) {
          resolveNameServiceAddress(name: $name)
        }
      `;

      const response = await fetch(this.suiGraphQlUrl, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          query,
          variables: { name: `${name}.sui` },
        }),
      });

      const result = (await response.json()) as {
        data?: { resolveNameServiceAddress?: string };
      };
      return result?.data?.resolveNameServiceAddress ?? null;
    } catch {
      return null;
    }
  }

  /**
   * Fetch resource info from Sui
   */
  private async fetchResourceInfo(
    objectId: string,
    path: string
  ): Promise<{
    blobId: string;
    blobHashBase64: string;
    headers: Record<string, string>;
    version: string;
    quiltPatchId?: string;
  } | null> {
    try {
      // Derive dynamic field ID for resource path
      // This requires knowing the Move type tags
      const query = `
        query GetResource($objectId: SuiAddress!, $path: String!) {
          object(address: $objectId) {
            dynamicField(
              name: {
                type: "${this.network.packageId}::site::ResourceName"
                bcs: "${this.encodePathToBcs(path)}"
              }
            ) {
              value {
                ... on MoveValue {
                  json
                }
              }
            }
            version
          }
        }
      `;

      const response = await fetch(this.suiGraphQlUrl, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          query,
          variables: { objectId, path },
        }),
      });

      const result = (await response.json()) as {
        data?: {
          object?: {
            dynamicField?: { value?: { json?: { blob_id?: string; blob_hash?: string; headers?: Record<string, string> } } };
            version?: string;
          };
        };
      };
      const value = result?.data?.object?.dynamicField?.value?.json;

      if (!value) {
        return null;
      }

      return {
        blobId: value.blob_id ?? '',
        blobHashBase64: value.blob_hash ?? '',
        headers: value.headers ?? {},
        version: result?.data?.object?.version ?? '0',
        quiltPatchId: value.headers?.['x-wal-quilt-patch-internal-id'],
      };
    } catch {
      return null;
    }
  }

  /**
   * Encode a path to BCS for dynamic field lookup
   */
  private encodePathToBcs(path: string): string {
    // Simple BCS encoding: length-prefixed UTF-8 string
    const bytes = new TextEncoder().encode(path);
    const lengthBytes = new Uint8Array([bytes.length]);
    const combined = new Uint8Array(lengthBytes.length + bytes.length);
    combined.set(lengthBytes);
    combined.set(bytes, lengthBytes.length);
    return Buffer.from(combined).toString('base64');
  }

  /**
   * Fetch blob content from Walrus
   */
  private async fetchBlobContent(resourceInfo: {
    blobId: string;
    quiltPatchId?: string;
  }): Promise<ArrayBuffer> {
    if (resourceInfo.quiltPatchId) {
      // Fetch via quilt patch ID
      const content = await this.walrusClient.readBlobByPatchId(resourceInfo.quiltPatchId);
      return content.buffer.slice(
        content.byteOffset,
        content.byteOffset + content.byteLength
      ) as ArrayBuffer;
    } else {
      // Fetch full blob
      const content = await this.walrusClient.readBlob(resourceInfo.blobId);
      return content.buffer.slice(
        content.byteOffset,
        content.byteOffset + content.byteLength
      ) as ArrayBuffer;
    }
  }

  /**
   * Match a path against routes
   */
  private matchRoute(path: string, routes: Routes): string | null {
    // Try exact match first
    if (routes.has(path)) {
      return routes.get(path)!;
    }

    // Try pattern matches (longest match wins)
    const matches: Array<{ pattern: string; target: string; specificity: number }> = [];

    for (const [pattern, target] of routes) {
      if (this.matchPattern(path, pattern)) {
        matches.push({ pattern, target, specificity: pattern.length });
      }
    }

    if (matches.length === 0) {
      return null;
    }

    // Return the most specific match
    matches.sort((a, b) => b.specificity - a.specificity);
    return matches[0].target;
  }

  /**
   * Match a path against a route pattern
   */
  private matchPattern(path: string, pattern: string): boolean {
    // Simple glob matching for *
    if (pattern.endsWith('/*')) {
      const prefix = pattern.slice(0, -2);
      return path.startsWith(prefix);
    }

    if (pattern.endsWith('/**')) {
      const prefix = pattern.slice(0, -3);
      return path.startsWith(prefix);
    }

    return path === pattern;
  }
}

// Helper functions

function bigintToBytes32(value: bigint): Uint8Array {
  const bytes = new Uint8Array(32);
  for (let i = 0; i < 32; i++) {
    bytes[i] = Number(value & 0xffn);
    value >>= 8n;
  }
  return bytes;
}
