/**
 * High-level blob storage operations for site publishing
 */

import { readFile } from 'node:fs/promises';
import { WalrusClient, type StoreBlobOptions } from './WalrusClient.js';
import { computeBlobHashLe } from '../utils/hash.js';
import { blobIdToU256 } from '../utils/base64.js';
import type { NetworkConfig, ResourceDescriptor, ProgressHandler } from '../types/index.js';

/**
 * Result of storing a file
 */
export interface StoredFile {
  /** File path */
  path: string;
  /** Walrus blob ID (base64url) */
  blobId: string;
  /** Blob ID as u256 */
  blobIdU256: bigint;
  /** SHA256 hash as LE u256 */
  blobHashLe: bigint;
  /** File size in bytes */
  size: number;
  /** Whether blob was newly created */
  isNew: boolean;
  /** Storage cost (if new) */
  cost?: number;
}

/**
 * Options for storing files
 */
export interface StoreFilesOptions extends StoreBlobOptions {
  /** Progress handler */
  onProgress?: ProgressHandler;
}

/**
 * High-level blob storage service
 */
export class BlobStorage {
  private client: WalrusClient;

  constructor(network: NetworkConfig) {
    this.client = new WalrusClient(network);
  }

  /**
   * Store raw content as a blob
   *
   * @param content - Content to store
   * @param options - Storage options
   * @returns Storage result
   */
  async storeContent(
    content: Uint8Array,
    options: StoreBlobOptions = {}
  ): Promise<{ blobId: string; blobIdU256: bigint; blobHashLe: bigint; isNew: boolean; cost?: number }> {
    const blobHashLe = computeBlobHashLe(content);
    const result = await this.client.storeBlob(content, options);

    return {
      blobId: result.blobId,
      blobIdU256: blobIdToU256(result.blobId),
      blobHashLe,
      isNew: result.isNew,
      cost: result.cost,
    };
  }

  /**
   * Store a file as a blob
   *
   * @param filePath - Path to file
   * @param sitePath - Path in the site (e.g., "/index.html")
   * @param options - Storage options
   * @returns Stored file info
   */
  async storeFile(
    filePath: string,
    sitePath: string,
    options: StoreBlobOptions = {}
  ): Promise<StoredFile> {
    const content = await readFile(filePath);
    const result = await this.storeContent(content, options);

    return {
      path: sitePath,
      blobId: result.blobId,
      blobIdU256: result.blobIdU256,
      blobHashLe: result.blobHashLe,
      size: content.length,
      isNew: result.isNew,
      cost: result.cost,
    };
  }

  /**
   * Store multiple files as blobs
   *
   * @param files - Array of { filePath, sitePath }
   * @param options - Storage options
   * @returns Array of stored file info
   */
  async storeFiles(
    files: Array<{ filePath: string; sitePath: string }>,
    options: StoreFilesOptions = {}
  ): Promise<StoredFile[]> {
    const { onProgress, ...storageOptions } = options;
    const results: StoredFile[] = [];
    let totalBytes = 0;

    for (let i = 0; i < files.length; i++) {
      const { filePath, sitePath } = files[i];
      const content = await readFile(filePath);
      totalBytes += content.length;

      onProgress?.({
        phase: 'uploading',
        file: sitePath,
        bytes: 0,
        totalBytes: content.length,
        fileIndex: i + 1,
        totalFiles: files.length,
      });

      const result = await this.storeContent(content, storageOptions);

      onProgress?.({
        phase: 'uploading',
        file: sitePath,
        bytes: content.length,
        totalBytes: content.length,
        fileIndex: i + 1,
        totalFiles: files.length,
      });

      results.push({
        path: sitePath,
        blobId: result.blobId,
        blobIdU256: result.blobIdU256,
        blobHashLe: result.blobHashLe,
        size: content.length,
        isNew: result.isNew,
        cost: result.cost,
      });
    }

    return results;
  }

  /**
   * Store resources and update their blob info
   *
   * @param resources - Resource descriptors (will be mutated with blob info)
   * @param options - Storage options
   * @returns Resources with blob info filled in
   */
  async storeResources(
    resources: ResourceDescriptor[],
    options: StoreFilesOptions = {}
  ): Promise<ResourceDescriptor[]> {
    const { onProgress, ...storageOptions } = options;

    for (let i = 0; i < resources.length; i++) {
      const resource = resources[i];

      onProgress?.({
        phase: 'uploading',
        file: resource.path,
        bytes: 0,
        totalBytes: resource.unencodedSize,
        fileIndex: i + 1,
        totalFiles: resources.length,
      });

      const content = await readFile(resource.fullPath);
      const result = await this.storeContent(content, storageOptions);

      // Update resource with blob info
      resource.blobIdU256 = result.blobIdU256;

      onProgress?.({
        phase: 'uploading',
        file: resource.path,
        bytes: content.length,
        totalBytes: resource.unencodedSize,
        fileIndex: i + 1,
        totalFiles: resources.length,
      });
    }

    return resources;
  }

  /**
   * Read a blob
   *
   * @param blobId - Base64url-encoded blob ID
   * @returns Blob content
   */
  async readBlob(blobId: string): Promise<Uint8Array> {
    return this.client.readBlob(blobId);
  }

  /**
   * Check if a blob exists
   *
   * @param blobId - Base64url-encoded blob ID
   * @returns true if blob exists
   */
  async blobExists(blobId: string): Promise<boolean> {
    return this.client.blobExists(blobId);
  }

  /**
   * Delete a blob (if deletable)
   *
   * @param blobId - Base64url-encoded blob ID
   * @returns true if deleted
   */
  async deleteBlob(blobId: string): Promise<boolean> {
    return this.client.deleteBlob(blobId);
  }

  /**
   * Get blob URL
   *
   * @param blobId - Base64url-encoded blob ID
   * @returns Full URL to blob
   */
  getBlobUrl(blobId: string): string {
    return this.client.getBlobUrl(blobId);
  }
}
