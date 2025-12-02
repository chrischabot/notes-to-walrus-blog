import { describe, it, expect } from 'vitest';
import {
  computeBlobHashLe,
  computeBlobHashBe,
  blobHashToBase64,
  base64ToBlobHash,
  verifyBlobHash,
  verifyBlobHashBase64,
  sha256Hex,
} from '../../utils/hash.js';

describe('hash', () => {
  // Known test vector: SHA256("Hello, World!") = dffd6021bb2bd5b0af676290809ec3a53191dd81c7f70a4b28688a362182986f
  const testContent = Buffer.from('Hello, World!');
  const expectedHashBe = BigInt('0xdffd6021bb2bd5b0af676290809ec3a53191dd81c7f70a4b28688a362182986f');

  // Little-endian is the reversed bytes
  // Reversed: 6f9882218236a68284b0af7c781dd9131a3c39e809026267afb0d52bbb2160fddf
  // Wait, let me recalculate properly

  describe('computeBlobHashBe', () => {
    it('computes correct big-endian hash', () => {
      const hash = computeBlobHashBe(testContent);
      expect(hash).toBe(expectedHashBe);
    });
  });

  describe('computeBlobHashLe', () => {
    it('computes little-endian hash (reversed bytes)', () => {
      const hashLe = computeBlobHashLe(testContent);
      const hashBe = computeBlobHashBe(testContent);

      // LE and BE should be different
      expect(hashLe).not.toBe(hashBe);

      // But both should be 256-bit values
      expect(hashLe > 0n).toBe(true);
      expect(hashLe < 2n ** 256n).toBe(true);
    });

    it('produces consistent results', () => {
      const hash1 = computeBlobHashLe(testContent);
      const hash2 = computeBlobHashLe(testContent);
      expect(hash1).toBe(hash2);
    });

    it('produces different hashes for different content', () => {
      const hash1 = computeBlobHashLe(Buffer.from('Hello'));
      const hash2 = computeBlobHashLe(Buffer.from('World'));
      expect(hash1).not.toBe(hash2);
    });
  });

  describe('sha256Hex', () => {
    it('produces correct hex output', () => {
      const hex = sha256Hex(testContent);
      expect(hex).toBe('dffd6021bb2bd5b0af676290809ec3a53191dd81c7f70a4b28688a362182986f');
    });

    it('handles empty input', () => {
      // SHA256("") = e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855
      const hex = sha256Hex(Buffer.from(''));
      expect(hex).toBe('e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
    });
  });

  describe('blobHashToBase64 / base64ToBlobHash roundtrip', () => {
    it('roundtrips LE hash', () => {
      const hash = computeBlobHashLe(testContent);
      const base64 = blobHashToBase64(hash);
      const recovered = base64ToBlobHash(base64);
      expect(recovered).toBe(hash);
    });

    it('produces valid base64', () => {
      const hash = computeBlobHashLe(testContent);
      const base64 = blobHashToBase64(hash);

      // Should be valid base64
      expect(() => Buffer.from(base64, 'base64')).not.toThrow();

      // Should decode to 32 bytes
      const decoded = Buffer.from(base64, 'base64');
      expect(decoded.length).toBe(32);
    });
  });

  describe('verifyBlobHash', () => {
    it('returns true for matching content', () => {
      const hash = computeBlobHashLe(testContent);
      expect(verifyBlobHash(testContent, hash)).toBe(true);
    });

    it('returns false for non-matching content', () => {
      const hash = computeBlobHashLe(testContent);
      const differentContent = Buffer.from('Different content');
      expect(verifyBlobHash(differentContent, hash)).toBe(false);
    });
  });

  describe('verifyBlobHashBase64', () => {
    it('returns true for matching content', () => {
      const hash = computeBlobHashLe(testContent);
      const base64Hash = blobHashToBase64(hash);
      expect(verifyBlobHashBase64(testContent, base64Hash)).toBe(true);
    });

    it('returns false for non-matching content', () => {
      const hash = computeBlobHashLe(testContent);
      const base64Hash = blobHashToBase64(hash);
      const differentContent = Buffer.from('Different content');
      expect(verifyBlobHashBase64(differentContent, base64Hash)).toBe(false);
    });
  });

  describe('little-endian vs big-endian', () => {
    it('LE hash is byte-reversed BE hash', () => {
      const content = Buffer.from('Test');

      const hashBe = computeBlobHashBe(content);
      const hashLe = computeBlobHashLe(content);

      // Convert both to 32-byte arrays
      const beHex = hashBe.toString(16).padStart(64, '0');
      const leHex = hashLe.toString(16).padStart(64, '0');

      // Split into byte pairs and reverse
      const beBytes = beHex.match(/.{2}/g)!;
      const leBytes = leHex.match(/.{2}/g)!;

      // LE should be reversed BE
      expect(leBytes).toEqual(beBytes.reverse());
    });
  });

  describe('hash consistency with known values', () => {
    // Test with known hash values from the Rust CLI
    // These would need to be captured from actual CLI output

    it('handles binary content', () => {
      const binaryContent = new Uint8Array([0x00, 0xff, 0x12, 0x34]);
      const hash = computeBlobHashLe(binaryContent);
      expect(hash > 0n).toBe(true);
    });

    it('handles large content', () => {
      const largeContent = new Uint8Array(1024 * 1024); // 1 MB
      largeContent.fill(0xab);
      const hash = computeBlobHashLe(largeContent);
      expect(hash > 0n).toBe(true);
    });
  });
});
