/**
 * Quilt packing for efficient blob storage
 *
 * Quilts group multiple resources into a single blob, with each resource
 * being a "patch" within the quilt. This reduces storage costs and
 * improves deduplication.
 *
 * Patch ID format: 37 bytes base64url encoded
 * - 32 bytes: Quilt blob ID (u256 big-endian)
 * - 1 byte: Version (currently 0)
 * - 2 bytes: Start offset (big-endian u16)
 * - 2 bytes: End offset (big-endian u16)
 */

import { readFile } from 'node:fs/promises';
import type { ResourceDescriptor, NetworkConfig } from '../types/index.js';
import { WalrusClient, type StoreBlobOptions } from '../walrus/WalrusClient.js';
import { blobIdToU256 } from '../utils/base64.js';

/**
 * Default maximum quilt size in bytes (512 MiB)
 */
export const DEFAULT_MAX_QUILT_SIZE = 512 * 1024 * 1024;

/**
 * Quilt version byte
 */
export const QUILT_VERSION = 0;

/**
 * Patch ID size in bytes
 */
export const PATCH_ID_SIZE = 37;

/**
 * Maximum patch index (u16)
 */
export const MAX_PATCH_INDEX = 65535;

/**
 * A patch within a quilt
 */
export interface QuiltPatch {
  /** Resource being packed */
  resource: ResourceDescriptor;
  /** Content bytes */
  content: Uint8Array;
  /** Start offset within quilt */
  startOffset: number;
  /** End offset within quilt (exclusive) */
  endOffset: number;
}

/**
 * A packed quilt ready for storage
 */
export interface PackedQuilt {
  /** Combined content of all patches */
  content: Uint8Array;
  /** Patches within this quilt */
  patches: QuiltPatch[];
  /** Total size in bytes */
  size: number;
}

/**
 * Result of storing quilts
 */
export interface StoredQuilt {
  /** Walrus blob ID (base64url) */
  blobId: string;
  /** Blob ID as u256 */
  blobIdU256: bigint;
  /** Patches with their IDs filled in */
  patches: Array<{
    resource: ResourceDescriptor;
    patchInternalIdHex: string;
  }>;
}

/**
 * Options for quilt storage
 */
export interface StoreQuiltsOptions extends StoreBlobOptions {
  /** Maximum size of a single quilt in bytes */
  maxQuiltSize?: number;
  /** Whether to skip quilt packing (store each file separately) */
  skipQuilts?: boolean;
}

/**
 * Quilt packer for efficient blob storage
 */
export class QuiltPacker {
  private readonly maxQuiltSize: number;

  constructor(maxQuiltSize: number = DEFAULT_MAX_QUILT_SIZE) {
    this.maxQuiltSize = maxQuiltSize;
  }

  /**
   * Pack resources into quilts
   *
   * Groups resources by size to maximize packing efficiency.
   *
   * @param resources - Resources with content loaded
   * @returns Array of packed quilts
   */
  packResources(resources: Array<{ resource: ResourceDescriptor; content: Uint8Array }>): PackedQuilt[] {
    const quilts: PackedQuilt[] = [];

    // Sort by size descending for better bin packing
    const sorted = [...resources].sort((a, b) => b.content.length - a.content.length);

    // Simple first-fit decreasing bin packing
    const bins: Array<{ patches: QuiltPatch[]; size: number }> = [];

    for (const { resource, content } of sorted) {
      if (content.length > this.maxQuiltSize) {
        throw new Error(
          `Resource ${resource.path} (${content.length} bytes) exceeds max quilt size (${this.maxQuiltSize} bytes)`
        );
      }

      // Find first bin with enough space
      let placed = false;
      for (const bin of bins) {
        if (bin.size + content.length <= this.maxQuiltSize && bin.patches.length < MAX_PATCH_INDEX) {
          const startOffset = bin.size;
          bin.patches.push({
            resource,
            content,
            startOffset,
            endOffset: startOffset + content.length,
          });
          bin.size += content.length;
          placed = true;
          break;
        }
      }

      // Create new bin if needed
      if (!placed) {
        bins.push({
          patches: [
            {
              resource,
              content,
              startOffset: 0,
              endOffset: content.length,
            },
          ],
          size: content.length,
        });
      }
    }

    // Convert bins to packed quilts
    for (const bin of bins) {
      // Sort patches by original order for determinism
      bin.patches.sort((a, b) => a.resource.path.localeCompare(b.resource.path));

      // Recalculate offsets after sorting
      let offset = 0;
      for (const patch of bin.patches) {
        patch.startOffset = offset;
        patch.endOffset = offset + patch.content.length;
        offset += patch.content.length;
      }

      // Combine content
      const combined = new Uint8Array(bin.size);
      for (const patch of bin.patches) {
        combined.set(patch.content, patch.startOffset);
      }

      quilts.push({
        content: combined,
        patches: bin.patches,
        size: bin.size,
      });
    }

    return quilts;
  }
}

/**
 * Derive patch internal ID from quilt blob ID and offsets
 *
 * Format: 37 bytes base64url encoded
 * - 32 bytes: Quilt blob ID (u256 big-endian)
 * - 1 byte: Version (0)
 * - 2 bytes: Start offset (big-endian u16, in units of 256 bytes)
 * - 2 bytes: End offset (big-endian u16, in units of 256 bytes)
 *
 * @param quiltBlobIdU256 - Quilt blob ID as u256
 * @param startOffset - Start byte offset
 * @param endOffset - End byte offset
 * @returns Patch internal ID as hex string
 */
export function derivePatchInternalId(
  quiltBlobIdU256: bigint,
  startOffset: number,
  endOffset: number
): string {
  const buffer = new Uint8Array(PATCH_ID_SIZE);

  // 32 bytes: Quilt blob ID (big-endian u256)
  const blobIdBytes = bigintToBytes32(quiltBlobIdU256);
  buffer.set(blobIdBytes, 0);

  // 1 byte: Version
  buffer[32] = QUILT_VERSION;

  // 2 bytes: Start offset in 256-byte units (big-endian u16)
  const startUnit = Math.floor(startOffset / 256);
  buffer[33] = (startUnit >> 8) & 0xff;
  buffer[34] = startUnit & 0xff;

  // 2 bytes: End offset in 256-byte units (big-endian u16)
  const endUnit = Math.ceil(endOffset / 256);
  buffer[35] = (endUnit >> 8) & 0xff;
  buffer[36] = endUnit & 0xff;

  // Return as hex string (for storage in ResourceDescriptor)
  return bytesToHex(buffer);
}

/**
 * Encode patch internal ID for HTTP header
 *
 * @param patchInternalIdHex - Patch ID as hex string
 * @returns Base64url encoded patch ID
 */
export function encodePatchIdForHeader(patchInternalIdHex: string): string {
  const bytes = hexToBytes(patchInternalIdHex);
  return bytesToBase64Url(bytes);
}

/**
 * Decode patch internal ID from HTTP header
 *
 * @param base64url - Base64url encoded patch ID
 * @returns Parsed patch info
 */
export function decodePatchId(base64url: string): {
  quiltBlobIdU256: bigint;
  version: number;
  startUnit: number;
  endUnit: number;
} {
  const bytes = base64UrlToBytes(base64url);

  if (bytes.length !== PATCH_ID_SIZE) {
    throw new Error(`Invalid patch ID size: ${bytes.length}, expected ${PATCH_ID_SIZE}`);
  }

  // 32 bytes: Quilt blob ID
  const blobIdBytes = bytes.slice(0, 32);
  const quiltBlobIdU256 = bytes32ToBigint(blobIdBytes);

  // 1 byte: Version
  const version = bytes[32];

  // 2 bytes: Start unit (big-endian)
  const startUnit = (bytes[33] << 8) | bytes[34];

  // 2 bytes: End unit (big-endian)
  const endUnit = (bytes[35] << 8) | bytes[36];

  return { quiltBlobIdU256, version, startUnit, endUnit };
}

/**
 * Store resources as quilts
 *
 * @param resources - Resources to store
 * @param network - Network configuration
 * @param options - Storage options
 * @returns Resources with blob info filled in
 */
export async function storeQuilts(
  resources: ResourceDescriptor[],
  network: NetworkConfig,
  options: StoreQuiltsOptions = {}
): Promise<ResourceDescriptor[]> {
  const { maxQuiltSize = DEFAULT_MAX_QUILT_SIZE, skipQuilts = false, ...storageOptions } = options;

  const client = new WalrusClient(network);

  if (skipQuilts) {
    // Store each resource as individual blob (no quilting)
    return storeIndividualBlobs(resources, client, storageOptions);
  }

  // Load content for all resources
  const resourcesWithContent = await Promise.all(
    resources.map(async (resource) => {
      const content = resource.fullPath
        ? await readFile(resource.fullPath)
        : new Uint8Array(0);
      return { resource, content };
    })
  );

  // Pack into quilts
  const packer = new QuiltPacker(maxQuiltSize);
  const quilts = packer.packResources(resourcesWithContent);

  // Store each quilt
  for (const quilt of quilts) {
    const result = await client.storeBlob(quilt.content, storageOptions);
    const blobIdU256 = blobIdToU256(result.blobId);

    // Fill in blob info for each patch
    for (const patch of quilt.patches) {
      patch.resource.blobIdU256 = blobIdU256;
      patch.resource.quiltPatchInternalIdHex = derivePatchInternalId(
        blobIdU256,
        patch.startOffset,
        patch.endOffset
      );
    }
  }

  return resources;
}

/**
 * Store resources as individual blobs (no quilting)
 */
async function storeIndividualBlobs(
  resources: ResourceDescriptor[],
  client: WalrusClient,
  options: StoreBlobOptions
): Promise<ResourceDescriptor[]> {
  for (const resource of resources) {
    const content = resource.fullPath
      ? await readFile(resource.fullPath)
      : new Uint8Array(0);

    const result = await client.storeBlob(content, options);
    resource.blobIdU256 = blobIdToU256(result.blobId);
    // No quiltPatchInternalIdHex for non-quilted resources
  }

  return resources;
}

// Helper functions

function bigintToBytes32(value: bigint): Uint8Array {
  const bytes = new Uint8Array(32);
  for (let i = 31; i >= 0; i--) {
    bytes[i] = Number(value & 0xffn);
    value >>= 8n;
  }
  return bytes;
}

function bytes32ToBigint(bytes: Uint8Array): bigint {
  let value = 0n;
  for (let i = 0; i < 32; i++) {
    value = (value << 8n) | BigInt(bytes[i]);
  }
  return value;
}

function bytesToHex(bytes: Uint8Array): string {
  return Array.from(bytes)
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

function hexToBytes(hex: string): Uint8Array {
  const normalized = hex.startsWith('0x') ? hex.slice(2) : hex;
  const bytes = new Uint8Array(normalized.length / 2);
  for (let i = 0; i < bytes.length; i++) {
    bytes[i] = parseInt(normalized.substr(i * 2, 2), 16);
  }
  return bytes;
}

function bytesToBase64Url(bytes: Uint8Array): string {
  const base64 = Buffer.from(bytes).toString('base64');
  return base64.replace(/\+/g, '-').replace(/\//g, '_').replace(/=/g, '');
}

function base64UrlToBytes(base64url: string): Uint8Array {
  const base64 = base64url.replace(/-/g, '+').replace(/_/g, '/');
  const padded = base64 + '==='.slice((base64.length + 3) % 4);
  return new Uint8Array(Buffer.from(padded, 'base64'));
}
