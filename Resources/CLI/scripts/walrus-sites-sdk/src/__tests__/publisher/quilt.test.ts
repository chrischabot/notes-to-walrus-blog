import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import {
  QuiltPacker,
  derivePatchInternalId,
  encodePatchIdForHeader,
  decodePatchId,
  DEFAULT_MAX_QUILT_SIZE,
  QUILT_VERSION,
  PATCH_ID_SIZE,
  MAX_PATCH_INDEX,
} from '../../publisher/quilt.js';
import type { ResourceDescriptor } from '../../types/index.js';

// Helper to create a mock resource
function createMockResource(path: string, size: number): { resource: ResourceDescriptor; content: Uint8Array } {
  const content = new Uint8Array(size).fill(0x42);
  return {
    resource: {
      path,
      fullPath: `/mock${path}`,
      headers: { 'content-type': 'application/octet-stream' },
      contentType: 'application/octet-stream',
      blobHashLe: 0n,
      unencodedSize: size,
    },
    content,
  };
}

describe('QuiltPacker', () => {
  it('packs small resources into single quilt', () => {
    const packer = new QuiltPacker();
    const resources = [
      createMockResource('/file1.txt', 100),
      createMockResource('/file2.txt', 200),
      createMockResource('/file3.txt', 150),
    ];

    const quilts = packer.packResources(resources);

    expect(quilts).toHaveLength(1);
    expect(quilts[0].size).toBe(450);
    expect(quilts[0].patches).toHaveLength(3);
  });

  it('splits resources across multiple quilts when size exceeded', () => {
    const packer = new QuiltPacker(500); // Small max size for testing
    const resources = [
      createMockResource('/file1.txt', 300),
      createMockResource('/file2.txt', 300),
    ];

    const quilts = packer.packResources(resources);

    expect(quilts).toHaveLength(2);
    expect(quilts[0].patches).toHaveLength(1);
    expect(quilts[1].patches).toHaveLength(1);
  });

  it('sorts patches by path for determinism', () => {
    const packer = new QuiltPacker();
    const resources = [
      createMockResource('/z.txt', 100),
      createMockResource('/a.txt', 100),
      createMockResource('/m.txt', 100),
    ];

    const quilts = packer.packResources(resources);

    expect(quilts[0].patches[0].resource.path).toBe('/a.txt');
    expect(quilts[0].patches[1].resource.path).toBe('/m.txt');
    expect(quilts[0].patches[2].resource.path).toBe('/z.txt');
  });

  it('calculates correct offsets', () => {
    const packer = new QuiltPacker();
    const resources = [
      createMockResource('/file1.txt', 100),
      createMockResource('/file2.txt', 200),
      createMockResource('/file3.txt', 150),
    ];

    const quilts = packer.packResources(resources);
    const patches = quilts[0].patches;

    // After sorting by path: file1, file2, file3
    expect(patches[0].startOffset).toBe(0);
    expect(patches[0].endOffset).toBe(100);
    expect(patches[1].startOffset).toBe(100);
    expect(patches[1].endOffset).toBe(300);
    expect(patches[2].startOffset).toBe(300);
    expect(patches[2].endOffset).toBe(450);
  });

  it('throws on resource exceeding max quilt size', () => {
    const packer = new QuiltPacker(100);
    const resources = [createMockResource('/large.bin', 200)];

    expect(() => packer.packResources(resources)).toThrow('exceeds max quilt size');
  });

  it('handles empty resource list', () => {
    const packer = new QuiltPacker();
    const quilts = packer.packResources([]);

    expect(quilts).toHaveLength(0);
  });

  it('handles single resource', () => {
    const packer = new QuiltPacker();
    const resources = [createMockResource('/only.txt', 100)];

    const quilts = packer.packResources(resources);

    expect(quilts).toHaveLength(1);
    expect(quilts[0].patches).toHaveLength(1);
    expect(quilts[0].size).toBe(100);
  });

  it('uses first-fit decreasing bin packing', () => {
    const packer = new QuiltPacker(300);
    const resources = [
      createMockResource('/small1.txt', 50),
      createMockResource('/large.txt', 200),
      createMockResource('/small2.txt', 80),
    ];

    const quilts = packer.packResources(resources);

    // Large (200) + small1 (50) = 250 fits in one bin
    // small2 (80) also fits: 250 + 80 = 330 > 300, so new bin
    expect(quilts).toHaveLength(2);
  });

  it('combines content correctly', () => {
    const packer = new QuiltPacker();
    const resource1 = createMockResource('/a.txt', 3);
    resource1.content[0] = 0x41; // 'A'
    resource1.content[1] = 0x42; // 'B'
    resource1.content[2] = 0x43; // 'C'

    const resource2 = createMockResource('/b.txt', 2);
    resource2.content[0] = 0x58; // 'X'
    resource2.content[1] = 0x59; // 'Y'

    const quilts = packer.packResources([resource1, resource2]);
    const combined = quilts[0].content;

    expect(combined.length).toBe(5);
    expect(combined[0]).toBe(0x41);
    expect(combined[1]).toBe(0x42);
    expect(combined[2]).toBe(0x43);
    expect(combined[3]).toBe(0x58);
    expect(combined[4]).toBe(0x59);
  });
});

describe('derivePatchInternalId', () => {
  it('creates 37-byte patch ID', () => {
    const quiltBlobId = 0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdefn;
    const patchId = derivePatchInternalId(quiltBlobId, 0, 256);

    // Hex string should be 74 chars (37 bytes * 2)
    expect(patchId.length).toBe(74);
  });

  it('encodes blob ID in big-endian', () => {
    const quiltBlobId = 0x0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20n;
    const patchId = derivePatchInternalId(quiltBlobId, 0, 256);

    // First 64 hex chars (32 bytes) should be the blob ID
    const blobIdHex = patchId.slice(0, 64);
    expect(blobIdHex).toBe('0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20');
  });

  it('encodes version byte', () => {
    const quiltBlobId = 0n;
    const patchId = derivePatchInternalId(quiltBlobId, 0, 256);

    // Byte 32 (chars 64-65) should be version
    const versionHex = patchId.slice(64, 66);
    expect(versionHex).toBe('00');
  });

  it('encodes offsets in 256-byte units', () => {
    const quiltBlobId = 0n;

    // Start at 512, end at 1024 (in bytes)
    // In 256-byte units: start=2, end=4
    const patchId = derivePatchInternalId(quiltBlobId, 512, 1024);

    // Bytes 33-34 (chars 66-69) should be start unit (0x0002)
    const startHex = patchId.slice(66, 70);
    expect(startHex).toBe('0002');

    // Bytes 35-36 (chars 70-73) should be end unit (0x0004)
    const endHex = patchId.slice(70, 74);
    expect(endHex).toBe('0004');
  });

  it('rounds up end offset', () => {
    const quiltBlobId = 0n;

    // End at 257 bytes should round up to 2 units (512 bytes boundary)
    const patchId = derivePatchInternalId(quiltBlobId, 0, 257);

    const endHex = patchId.slice(70, 74);
    expect(endHex).toBe('0002');
  });

  it('handles zero offsets', () => {
    const quiltBlobId = 0n;
    const patchId = derivePatchInternalId(quiltBlobId, 0, 0);

    const startHex = patchId.slice(66, 70);
    const endHex = patchId.slice(70, 74);
    expect(startHex).toBe('0000');
    expect(endHex).toBe('0000');
  });
});

describe('encodePatchIdForHeader', () => {
  it('encodes patch ID as base64url', () => {
    const patchIdHex = '00'.repeat(37); // 37 zero bytes
    const encoded = encodePatchIdForHeader(patchIdHex);

    // Base64url of 37 zero bytes
    expect(encoded).toMatch(/^[A-Za-z0-9_-]+$/); // No + / =
    expect(encoded.length).toBe(50); // ceil(37 * 4 / 3) = 50 (without padding)
  });

  it('produces URL-safe encoding', () => {
    // Use bytes that would produce + and / in standard base64
    const patchIdHex = 'ff'.repeat(37);
    const encoded = encodePatchIdForHeader(patchIdHex);

    expect(encoded).not.toContain('+');
    expect(encoded).not.toContain('/');
    expect(encoded).not.toContain('=');
  });
});

describe('decodePatchId', () => {
  it('decodes patch ID correctly', () => {
    const quiltBlobId = 0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdefn;
    const startOffset = 256; // 1 unit
    const endOffset = 512; // 2 units

    const patchIdHex = derivePatchInternalId(quiltBlobId, startOffset, endOffset);
    const encoded = encodePatchIdForHeader(patchIdHex);
    const decoded = decodePatchId(encoded);

    expect(decoded.quiltBlobIdU256).toBe(quiltBlobId);
    expect(decoded.version).toBe(QUILT_VERSION);
    expect(decoded.startUnit).toBe(1);
    expect(decoded.endUnit).toBe(2);
  });

  it('roundtrips correctly', () => {
    const testCases = [
      { blobId: 0n, start: 0, end: 256 },
      { blobId: 1n, start: 0, end: 512 },
      { blobId: 2n ** 255n, start: 256, end: 1024 },
      { blobId: 2n ** 256n - 1n, start: 0, end: 65535 * 256 },
    ];

    for (const { blobId, start, end } of testCases) {
      const patchIdHex = derivePatchInternalId(blobId, start, end);
      const encoded = encodePatchIdForHeader(patchIdHex);
      const decoded = decodePatchId(encoded);

      expect(decoded.quiltBlobIdU256).toBe(blobId);
      expect(decoded.version).toBe(QUILT_VERSION);
      expect(decoded.startUnit).toBe(Math.floor(start / 256));
      expect(decoded.endUnit).toBe(Math.ceil(end / 256));
    }
  });

  it('throws on invalid size', () => {
    const invalidBase64 = 'AAAA'; // Too short
    expect(() => decodePatchId(invalidBase64)).toThrow('Invalid patch ID size');
  });
});

describe('constants', () => {
  it('has correct default max quilt size', () => {
    expect(DEFAULT_MAX_QUILT_SIZE).toBe(512 * 1024 * 1024);
  });

  it('has correct quilt version', () => {
    expect(QUILT_VERSION).toBe(0);
  });

  it('has correct patch ID size', () => {
    expect(PATCH_ID_SIZE).toBe(37);
  });

  it('has correct max patch index', () => {
    expect(MAX_PATCH_INDEX).toBe(65535);
  });
});
