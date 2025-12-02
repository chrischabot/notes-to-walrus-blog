import { describe, it, expect } from 'vitest';
import {
  bytesToBase36,
  base36ToBytes,
  objectIdToBase36,
  base36ToObjectId,
  getSiteUrl,
} from '../../utils/base36.js';

describe('base36', () => {
  describe('bytesToBase36', () => {
    it('converts zero bytes to "0"', () => {
      expect(bytesToBase36(new Uint8Array([0]))).toBe('0');
      expect(bytesToBase36(new Uint8Array([0, 0, 0]))).toBe('0');
    });

    it('converts single byte', () => {
      expect(bytesToBase36(new Uint8Array([1]))).toBe('1');
      expect(bytesToBase36(new Uint8Array([35]))).toBe('z');
      expect(bytesToBase36(new Uint8Array([36]))).toBe('10');
    });

    it('converts multiple bytes', () => {
      expect(bytesToBase36(new Uint8Array([1, 0]))).toBe('74');
      expect(bytesToBase36(new Uint8Array([255, 255]))).toBe('1ekf');
    });
  });

  describe('base36ToBytes', () => {
    it('converts "0" to zero byte', () => {
      expect(base36ToBytes('0')).toEqual(new Uint8Array([0]));
    });

    it('converts single digit', () => {
      expect(base36ToBytes('1')).toEqual(new Uint8Array([1]));
      expect(base36ToBytes('z')).toEqual(new Uint8Array([35]));
    });

    it('handles uppercase input', () => {
      expect(base36ToBytes('Z')).toEqual(new Uint8Array([35]));
      expect(base36ToBytes('ABC')).toEqual(base36ToBytes('abc'));
    });

    it('throws on invalid character', () => {
      expect(() => base36ToBytes('!')).toThrow('Invalid base36 character');
    });
  });

  describe('objectIdToBase36', () => {
    it('converts known object ID correctly', () => {
      const objectId = '0x05fb8843a23017cbf1c907bd559a2d6191b77bc595d4c83853cca14cc784c0a8';
      const expected = '5d8t4gd5q8x4xcfyctpygyr5pnk85x54o7ndeq2j4pg9l7rmw';
      expect(objectIdToBase36(objectId)).toBe(expected);
    });

    it('handles object ID without 0x prefix', () => {
      const objectId = '05fb8843a23017cbf1c907bd559a2d6191b77bc595d4c83853cca14cc784c0a8';
      const expected = '5d8t4gd5q8x4xcfyctpygyr5pnk85x54o7ndeq2j4pg9l7rmw';
      expect(objectIdToBase36(objectId)).toBe(expected);
    });

    it('pads short object IDs', () => {
      const objectId = '0x1';
      const result = objectIdToBase36(objectId);
      // Should be base36 of a 32-byte number with value 1
      expect(result).toBe('1');
    });

    it('throws on invalid hex', () => {
      expect(() => objectIdToBase36('0xGGGG')).toThrow('Invalid hex string');
    });
  });

  describe('base36ToObjectId', () => {
    it('converts known base36 correctly', () => {
      const base36 = '5d8t4gd5q8x4xcfyctpygyr5pnk85x54o7ndeq2j4pg9l7rmw';
      const expected = '0x05fb8843a23017cbf1c907bd559a2d6191b77bc595d4c83853cca14cc784c0a8';
      expect(base36ToObjectId(base36)).toBe(expected);
    });

    it('handles short input with padding', () => {
      const result = base36ToObjectId('1');
      expect(result).toBe('0x' + '0'.repeat(62) + '01');
    });
  });

  describe('roundtrip', () => {
    const testCases = [
      '0x0000000000000000000000000000000000000000000000000000000000000001',
      '0x05fb8843a23017cbf1c907bd559a2d6191b77bc595d4c83853cca14cc784c0a8',
      '0xf99aee9f21493e1590e7e5a9aea6f343a1f381031a04a732724871fc294be799',
      '0xffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff',
    ];

    testCases.forEach((objectId) => {
      it(`roundtrips ${objectId.slice(0, 20)}...`, () => {
        const base36 = objectIdToBase36(objectId);
        const recovered = base36ToObjectId(base36);
        expect(recovered).toBe(objectId);
      });
    });
  });

  describe('getSiteUrl', () => {
    it('generates testnet URL', () => {
      const objectId = '0x05fb8843a23017cbf1c907bd559a2d6191b77bc595d4c83853cca14cc784c0a8';
      const url = getSiteUrl(objectId, 'walrus.site');
      expect(url).toBe('https://5d8t4gd5q8x4xcfyctpygyr5pnk85x54o7ndeq2j4pg9l7rmw.walrus.site');
    });

    it('generates mainnet URL', () => {
      const objectId = '0x05fb8843a23017cbf1c907bd559a2d6191b77bc595d4c83853cca14cc784c0a8';
      const url = getSiteUrl(objectId, 'wal.app');
      expect(url).toBe('https://5d8t4gd5q8x4xcfyctpygyr5pnk85x54o7ndeq2j4pg9l7rmw.wal.app');
    });
  });
});
