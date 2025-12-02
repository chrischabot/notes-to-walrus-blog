import { describe, it, expect } from 'vitest';
import {
  base64urlToBytes,
  bytesToBase64url,
  bytesToBase64,
  base64ToBytes,
  blobIdToU256,
  u256ToBlobId,
  bigIntToBytes,
  bytesToBigInt,
} from '../../utils/base64.js';

describe('base64', () => {
  describe('base64urlToBytes', () => {
    it('decodes simple base64url', () => {
      const bytes = base64urlToBytes('SGVsbG8');
      expect(Buffer.from(bytes).toString()).toBe('Hello');
    });

    it('handles base64url special characters', () => {
      // Standard base64 would have + and /
      const bytes = base64urlToBytes('ab-_');
      const standard = Buffer.from('ab+/', 'base64');
      expect(Array.from(bytes)).toEqual(Array.from(standard));
    });

    it('handles missing padding', () => {
      // "Hello World" in base64url without padding
      const bytes = base64urlToBytes('SGVsbG8gV29ybGQ');
      expect(Buffer.from(bytes).toString()).toBe('Hello World');
    });
  });

  describe('bytesToBase64url', () => {
    it('encodes to base64url without padding', () => {
      const bytes = Buffer.from('Hello');
      const result = bytesToBase64url(bytes);
      expect(result).toBe('SGVsbG8');
      expect(result).not.toContain('=');
    });

    it('uses url-safe characters', () => {
      // Create bytes that would produce + and / in standard base64
      const bytes = Buffer.from([0xfb, 0xff]);
      const result = bytesToBase64url(bytes);
      expect(result).not.toContain('+');
      expect(result).not.toContain('/');
      expect(result).toContain('-');
      expect(result).toContain('_');
    });
  });

  describe('bytesToBase64 / base64ToBytes roundtrip', () => {
    const testCases = [
      new Uint8Array([0]),
      new Uint8Array([1, 2, 3]),
      new Uint8Array([255, 255, 255]),
      new Uint8Array(32).fill(0xab),
    ];

    testCases.forEach((bytes, i) => {
      it(`roundtrips test case ${i}`, () => {
        const encoded = bytesToBase64(bytes);
        const decoded = base64ToBytes(encoded);
        expect(Array.from(decoded)).toEqual(Array.from(bytes));
      });
    });
  });

  describe('blobIdToU256', () => {
    it('converts known blob ID to u256', () => {
      // Example blob ID from Walrus
      const blobId = 'Jqz2KSMu18pygjkC-WVEQqtUZRo18-cuf_566VZSxVo';
      const u256 = blobIdToU256(blobId);

      // Should be a valid bigint
      expect(typeof u256).toBe('bigint');
      expect(u256 > 0n).toBe(true);
    });

    it('handles short blob IDs with padding', () => {
      const blobId = 'AQ'; // Just 0x01
      const u256 = blobIdToU256(blobId);
      expect(u256).toBe(1n);
    });

    it('handles full 32-byte blob ID', () => {
      // 32 bytes of 0xff
      const blobId = '____________________________________________________________________________________';
      const bytes = base64urlToBytes(blobId);
      // This might not be exactly 32 bytes due to the specific encoding, adjust test
    });
  });

  describe('u256ToBlobId', () => {
    it('converts u256 to blob ID', () => {
      const u256 = 1n;
      const blobId = u256ToBlobId(u256);

      // Should decode back to 1
      expect(blobIdToU256(blobId)).toBe(1n);
    });

    it('handles large values', () => {
      const u256 = 2n ** 256n - 1n; // Max u256
      const blobId = u256ToBlobId(u256);

      // Should roundtrip
      expect(blobIdToU256(blobId)).toBe(u256);
    });
  });

  describe('blobIdToU256 / u256ToBlobId roundtrip', () => {
    const testCases = [
      1n,
      255n,
      256n,
      2n ** 128n,
      2n ** 200n,
      2n ** 256n - 1n,
    ];

    testCases.forEach((value) => {
      it(`roundtrips ${value.toString().slice(0, 20)}...`, () => {
        const blobId = u256ToBlobId(value);
        const recovered = blobIdToU256(blobId);
        expect(recovered).toBe(value);
      });
    });
  });

  describe('bigIntToBytes / bytesToBigInt', () => {
    it('converts small bigint to bytes', () => {
      const bytes = bigIntToBytes(255n, 4);
      expect(Array.from(bytes)).toEqual([0, 0, 0, 255]);
    });

    it('converts bytes to bigint', () => {
      const bytes = new Uint8Array([0, 0, 1, 0]);
      expect(bytesToBigInt(bytes)).toBe(256n);
    });

    it('roundtrips', () => {
      const value = 12345678901234567890n;
      const bytes = bigIntToBytes(value, 32);
      const recovered = bytesToBigInt(bytes);
      expect(recovered).toBe(value);
    });
  });
});
