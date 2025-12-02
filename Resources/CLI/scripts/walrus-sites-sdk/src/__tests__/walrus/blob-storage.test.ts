import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { WalrusClient, WalrusError } from '../../walrus/WalrusClient.js';
import { BlobStorage } from '../../walrus/blob-storage.js';
import { NETWORKS } from '../../types/network.js';

// Mock fetch globally
const mockFetch = vi.fn();
vi.stubGlobal('fetch', mockFetch);

describe('WalrusClient', () => {
  const network = NETWORKS.testnet;
  let client: WalrusClient;

  beforeEach(() => {
    client = new WalrusClient(network);
    mockFetch.mockReset();
  });

  afterEach(() => {
    vi.clearAllMocks();
  });

  describe('storeBlob', () => {
    it('returns blob ID for newly created blob', async () => {
      const mockResponse = {
        newlyCreated: {
          blobObject: {
            id: '0x123',
            blobId: 'Jqz2KSMu18pygjkC-WVEQqtUZRo18-cuf_566VZSxVo',
            storedEpoch: 100,
            registeredEpoch: 100,
            certifiedEpoch: 100,
            deletable: false,
          },
          cost: 1000000,
        },
      };

      mockFetch.mockResolvedValueOnce({
        ok: true,
        json: () => Promise.resolve(mockResponse),
      });

      const content = Buffer.from('Hello, World!');
      const result = await client.storeBlob(content);

      expect(result.blobId).toBe('Jqz2KSMu18pygjkC-WVEQqtUZRo18-cuf_566VZSxVo');
      expect(result.isNew).toBe(true);
      expect(result.cost).toBe(1000000);

      // Verify fetch was called correctly
      expect(mockFetch).toHaveBeenCalledOnce();
      const [url, options] = mockFetch.mock.calls[0];
      expect(url).toContain(network.publisherUrl);
      expect(url).toContain('/v1/blobs');
      expect(url).toContain('epochs=5');
      expect(options.method).toBe('PUT');
      expect(options.headers['Content-Type']).toBe('application/octet-stream');
    });

    it('returns blob ID for already certified blob', async () => {
      const mockResponse = {
        alreadyCertified: {
          blobId: 'Jqz2KSMu18pygjkC-WVEQqtUZRo18-cuf_566VZSxVo',
          endEpoch: 200,
          eventOrObject: {
            Event: { txDigest: '0xabc', eventSeq: '0' },
          },
        },
      };

      mockFetch.mockResolvedValueOnce({
        ok: true,
        json: () => Promise.resolve(mockResponse),
      });

      const content = Buffer.from('Hello, World!');
      const result = await client.storeBlob(content);

      expect(result.blobId).toBe('Jqz2KSMu18pygjkC-WVEQqtUZRo18-cuf_566VZSxVo');
      expect(result.isNew).toBe(false);
      expect(result.cost).toBeUndefined();
    });

    it('throws WalrusError on failure', async () => {
      mockFetch.mockResolvedValueOnce({
        ok: false,
        status: 500,
        statusText: 'Internal Server Error',
        text: () => Promise.resolve('Server error'),
      });

      const content = Buffer.from('Hello, World!');
      await expect(client.storeBlob(content)).rejects.toThrow(WalrusError);
    });

    it('passes deletable option', async () => {
      mockFetch.mockResolvedValueOnce({
        ok: true,
        json: () =>
          Promise.resolve({
            newlyCreated: {
              blobObject: { blobId: 'test', deletable: true },
              cost: 100,
            },
          }),
      });

      await client.storeBlob(Buffer.from('test'), { deletable: true });

      const [url] = mockFetch.mock.calls[0];
      expect(url).toContain('deletable=true');
    });

    it('passes custom epochs', async () => {
      mockFetch.mockResolvedValueOnce({
        ok: true,
        json: () =>
          Promise.resolve({
            newlyCreated: {
              blobObject: { blobId: 'test' },
              cost: 100,
            },
          }),
      });

      await client.storeBlob(Buffer.from('test'), { epochs: 10 });

      const [url] = mockFetch.mock.calls[0];
      expect(url).toContain('epochs=10');
    });
  });

  describe('readBlob', () => {
    it('returns blob content', async () => {
      const contentStr = 'Hello, World!';
      // Create a clean ArrayBuffer (not Buffer which shares memory pool)
      const encoder = new TextEncoder();
      const contentBytes = encoder.encode(contentStr);
      const arrayBuffer = contentBytes.buffer.slice(
        contentBytes.byteOffset,
        contentBytes.byteOffset + contentBytes.byteLength
      );

      mockFetch.mockResolvedValueOnce({
        ok: true,
        arrayBuffer: () => Promise.resolve(arrayBuffer),
      });

      const result = await client.readBlob('test-blob-id');

      expect(new TextDecoder().decode(result)).toBe(contentStr);
      expect(mockFetch).toHaveBeenCalledOnce();
      const [url] = mockFetch.mock.calls[0];
      expect(url).toContain(network.aggregatorUrl);
      expect(url).toContain('/v1/blobs/test-blob-id');
    });

    it('throws on 404', async () => {
      mockFetch.mockResolvedValueOnce({
        ok: false,
        status: 404,
        statusText: 'Not Found',
        text: () => Promise.resolve(''),
      });

      await expect(client.readBlob('nonexistent')).rejects.toThrow(WalrusError);
    });
  });

  describe('blobExists', () => {
    it('returns true for existing blob', async () => {
      mockFetch.mockResolvedValueOnce({ ok: true });

      const exists = await client.blobExists('test-blob-id');
      expect(exists).toBe(true);

      const [, options] = mockFetch.mock.calls[0];
      expect(options.method).toBe('HEAD');
    });

    it('returns false for non-existing blob', async () => {
      mockFetch.mockResolvedValueOnce({ ok: false, status: 404 });

      const exists = await client.blobExists('nonexistent');
      expect(exists).toBe(false);
    });
  });

  describe('getBlobUrl', () => {
    it('returns correct URL', () => {
      const url = client.getBlobUrl('test-blob-id');
      expect(url).toBe(`${network.aggregatorUrl}/v1/blobs/test-blob-id`);
    });
  });
});

describe('BlobStorage', () => {
  const network = NETWORKS.testnet;
  let storage: BlobStorage;

  beforeEach(() => {
    storage = new BlobStorage(network);
    mockFetch.mockReset();
  });

  describe('storeContent', () => {
    it('stores content and returns blob info', async () => {
      mockFetch.mockResolvedValueOnce({
        ok: true,
        json: () =>
          Promise.resolve({
            newlyCreated: {
              blobObject: {
                blobId: 'Jqz2KSMu18pygjkC-WVEQqtUZRo18-cuf_566VZSxVo',
              },
              cost: 100,
            },
          }),
      });

      const content = Buffer.from('Hello, World!');
      const result = await storage.storeContent(content);

      expect(result.blobId).toBe('Jqz2KSMu18pygjkC-WVEQqtUZRo18-cuf_566VZSxVo');
      expect(result.blobIdU256).toBeTypeOf('bigint');
      expect(result.blobHashLe).toBeTypeOf('bigint');
      expect(result.isNew).toBe(true);
    });

    it('computes correct hash', async () => {
      mockFetch.mockResolvedValueOnce({
        ok: true,
        json: () =>
          Promise.resolve({
            alreadyCertified: { blobId: 'test' },
          }),
      });

      const content = Buffer.from('Test content');
      const result1 = await storage.storeContent(content);

      mockFetch.mockResolvedValueOnce({
        ok: true,
        json: () =>
          Promise.resolve({
            alreadyCertified: { blobId: 'test' },
          }),
      });

      const result2 = await storage.storeContent(content);

      // Same content should produce same hash
      expect(result1.blobHashLe).toBe(result2.blobHashLe);
    });
  });
});
