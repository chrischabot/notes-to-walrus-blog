/**
 * Walrus HTTP client for blob storage operations
 */

import type { NetworkConfig } from '../types/index.js';

/**
 * Response when a blob is newly created
 */
export interface NewlyCreatedBlobResponse {
  newlyCreated: {
    blobObject: {
      id: string;
      blobId: string;
      storedEpoch: number;
      registeredEpoch: number;
      certifiedEpoch: number;
      deletable: boolean;
    };
    cost: number;
  };
}

/**
 * Response when a blob already exists
 */
export interface AlreadyCertifiedBlobResponse {
  alreadyCertified: {
    blobId: string;
    endEpoch: number;
    eventOrObject: {
      Event?: {
        txDigest: string;
        eventSeq: string;
      };
      Object?: {
        id: string;
        version: string;
      };
    };
  };
}

/**
 * Response from blob storage
 */
export type StoreBlobResponse = NewlyCreatedBlobResponse | AlreadyCertifiedBlobResponse;

/**
 * Options for storing a blob
 */
export interface StoreBlobOptions {
  /** Number of epochs to store */
  epochs?: number;
  /** Whether the blob should be deletable */
  deletable?: boolean;
}

/**
 * Error from Walrus API
 */
export class WalrusError extends Error {
  constructor(
    message: string,
    public readonly status?: number,
    public readonly body?: string
  ) {
    super(message);
    this.name = 'WalrusError';
  }
}

/**
 * Walrus HTTP client
 */
export class WalrusClient {
  constructor(private readonly network: NetworkConfig) {}

  /**
   * Store a blob to Walrus
   *
   * @param content - Blob content
   * @param options - Storage options
   * @returns Blob ID and storage info
   */
  async storeBlob(
    content: Uint8Array,
    options: StoreBlobOptions = {}
  ): Promise<{ blobId: string; isNew: boolean; cost?: number }> {
    const { epochs = 5, deletable = false } = options;

    const url = new URL('/v1/blobs', this.network.publisherUrl);
    url.searchParams.set('epochs', epochs.toString());
    if (deletable) {
      url.searchParams.set('deletable', 'true');
    }

    const response = await fetch(url.toString(), {
      method: 'PUT',
      headers: {
        'Content-Type': 'application/octet-stream',
      },
      body: content,
    });

    if (!response.ok) {
      const body = await response.text().catch(() => '');
      throw new WalrusError(
        `Failed to store blob: ${response.status} ${response.statusText}`,
        response.status,
        body
      );
    }

    const result = (await response.json()) as StoreBlobResponse;

    if ('newlyCreated' in result) {
      return {
        blobId: result.newlyCreated.blobObject.blobId,
        isNew: true,
        cost: result.newlyCreated.cost,
      };
    } else {
      return {
        blobId: result.alreadyCertified.blobId,
        isNew: false,
      };
    }
  }

  /**
   * Read a blob from Walrus
   *
   * @param blobId - Base64url-encoded blob ID
   * @returns Blob content
   */
  async readBlob(blobId: string): Promise<Uint8Array> {
    const url = new URL(`/v1/blobs/${blobId}`, this.network.aggregatorUrl);

    const response = await fetch(url.toString());

    if (!response.ok) {
      const body = await response.text().catch(() => '');
      throw new WalrusError(
        `Failed to read blob: ${response.status} ${response.statusText}`,
        response.status,
        body
      );
    }

    const buffer = await response.arrayBuffer();
    return new Uint8Array(buffer);
  }

  /**
   * Check if a blob exists
   *
   * @param blobId - Base64url-encoded blob ID
   * @returns true if blob exists
   */
  async blobExists(blobId: string): Promise<boolean> {
    const url = new URL(`/v1/blobs/${blobId}`, this.network.aggregatorUrl);

    const response = await fetch(url.toString(), {
      method: 'HEAD',
    });

    return response.ok;
  }

  /**
   * Get blob URL for direct access
   *
   * @param blobId - Base64url-encoded blob ID
   * @returns Full URL to blob
   */
  getBlobUrl(blobId: string): string {
    return new URL(`/v1/blobs/${blobId}`, this.network.aggregatorUrl).toString();
  }

  /**
   * Read blob by quilt patch ID
   *
   * @param patchId - Quilt patch ID
   * @returns Blob content
   */
  async readBlobByPatchId(patchId: string): Promise<Uint8Array> {
    const url = new URL(
      `/v1/blobs/by-quilt-patch-id/${patchId}`,
      this.network.aggregatorUrl
    );

    const response = await fetch(url.toString());

    if (!response.ok) {
      const body = await response.text().catch(() => '');
      throw new WalrusError(
        `Failed to read blob by patch ID: ${response.status} ${response.statusText}`,
        response.status,
        body
      );
    }

    const buffer = await response.arrayBuffer();
    return new Uint8Array(buffer);
  }

  /**
   * Delete a blob (if deletable)
   *
   * @param blobId - Base64url-encoded blob ID
   * @returns true if deleted
   */
  async deleteBlob(blobId: string): Promise<boolean> {
    const url = new URL(`/v1/blobs/${blobId}`, this.network.publisherUrl);

    const response = await fetch(url.toString(), {
      method: 'DELETE',
    });

    if (response.status === 404) {
      return false; // Blob not found
    }

    if (!response.ok) {
      const body = await response.text().catch(() => '');
      throw new WalrusError(
        `Failed to delete blob: ${response.status} ${response.statusText}`,
        response.status,
        body
      );
    }

    return true;
  }
}
