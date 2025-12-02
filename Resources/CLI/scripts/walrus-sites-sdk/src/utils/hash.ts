/**
 * Hash utilities for Walrus Sites
 *
 * CRITICAL: The on-chain blob_hash is stored as a u256 created from
 * LITTLE-ENDIAN SHA256 bytes. The Rust CLI reverses the digest before
 * constructing the u256.
 *
 * Portal compares base64(sha256(body)) against stored blob_hash (as base64 of u256 LE).
 * Wrong endianness = integrity failures.
 */

import { sha256 } from '@noble/hashes/sha256';
import { bytesToBase64, bigIntToBytes, bytesToBigInt } from './base64.js';

/**
 * Compute SHA256 hash of content as little-endian u256
 *
 * This is the format expected by the Walrus Sites Move contract.
 *
 * @param content - Content to hash
 * @returns SHA256 hash as little-endian u256 bigint
 */
export function computeBlobHashLe(content: Uint8Array): bigint {
  // Compute SHA256
  const hash = sha256(content);

  // Reverse bytes for little-endian
  const reversed = new Uint8Array(hash.length);
  for (let i = 0; i < hash.length; i++) {
    reversed[i] = hash[hash.length - 1 - i];
  }

  // Convert to bigint
  return bytesToBigInt(reversed);
}

/**
 * Compute SHA256 hash of content as big-endian u256
 *
 * This is the standard SHA256 hash without byte reversal.
 *
 * @param content - Content to hash
 * @returns SHA256 hash as big-endian u256 bigint
 */
export function computeBlobHashBe(content: Uint8Array): bigint {
  const hash = sha256(content);
  return bytesToBigInt(hash);
}

/**
 * Convert blob hash (LE u256) to base64 for portal comparison
 *
 * Portal stores blob_hash as base64-encoded u256 (little-endian).
 *
 * @param hash - Little-endian u256 hash
 * @returns Base64-encoded hash
 */
export function blobHashToBase64(hash: bigint): string {
  const bytes = bigIntToBytes(hash, 32);
  return bytesToBase64(bytes);
}

/**
 * Convert base64 blob hash to LE u256
 *
 * @param base64Hash - Base64-encoded hash from on-chain
 * @returns Little-endian u256 hash
 */
export function base64ToBlobHash(base64Hash: string): bigint {
  const bytes = Buffer.from(base64Hash, 'base64');
  return bytesToBigInt(new Uint8Array(bytes));
}

/**
 * Verify content integrity against stored blob hash
 *
 * @param content - Content to verify
 * @param storedHash - Stored blob hash as LE u256
 * @returns true if content matches hash
 */
export function verifyBlobHash(content: Uint8Array, storedHash: bigint): boolean {
  const computedHash = computeBlobHashLe(content);
  return computedHash === storedHash;
}

/**
 * Verify content integrity against base64 hash
 *
 * This is what the portal does: hash the body and compare.
 *
 * @param content - Content to verify
 * @param base64Hash - Base64-encoded hash from on-chain
 * @returns true if content matches hash
 */
export function verifyBlobHashBase64(content: Uint8Array, base64Hash: string): boolean {
  const storedHash = base64ToBlobHash(base64Hash);
  return verifyBlobHash(content, storedHash);
}

/**
 * Compute SHA256 hash and return as hex string
 *
 * @param content - Content to hash
 * @returns SHA256 hash as hex string (big-endian, standard format)
 */
export function sha256Hex(content: Uint8Array): string {
  const hash = sha256(content);
  return Array.from(hash)
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}
