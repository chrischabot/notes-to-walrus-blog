/**
 * Base36 encoding/decoding utilities for Sui object IDs
 *
 * Walrus Sites URLs use base36-encoded object IDs as subdomains:
 * https://{base36(object_id)}.walrus.site
 */

const BASE36_ALPHABET = '0123456789abcdefghijklmnopqrstuvwxyz';

/**
 * Convert bytes to base36 string
 */
export function bytesToBase36(bytes: Uint8Array): string {
  const base = BASE36_ALPHABET.length;
  const size = bytes.length * 2; // Approximate output size
  const encoding = new Array(size).fill(0);

  let high = size - 1;
  for (const digit of bytes) {
    let carry = digit;
    let it = size - 1;
    while (it > high || carry !== 0) {
      carry += 256 * encoding[it];
      encoding[it] = carry % base;
      carry = Math.floor(carry / base);
      it--;
    }
    high = it;
  }

  // Skip leading zeros and convert to characters
  const skip = encoding.findIndex((v) => v !== 0);
  if (skip === -1) {
    return '0'; // All zeros
  }
  return encoding
    .slice(skip)
    .map((c) => BASE36_ALPHABET[c])
    .join('');
}

/**
 * Convert base36 string to bytes
 */
export function base36ToBytes(str: string): Uint8Array {
  const base = BASE36_ALPHABET.length;
  const input = str.toLowerCase();

  // Estimate output size (ceil(input.length * log(36) / log(256)))
  const size = Math.ceil((input.length * Math.log(36)) / Math.log(256)) + 1;
  const bytes = new Array(size).fill(0);

  let high = size - 1;
  for (const char of input) {
    const digit = BASE36_ALPHABET.indexOf(char);
    if (digit === -1) {
      throw new Error(`Invalid base36 character: ${char}`);
    }

    let carry = digit;
    let it = size - 1;
    while (it > high || carry !== 0) {
      carry += base * bytes[it];
      bytes[it] = carry % 256;
      carry = Math.floor(carry / 256);
      it--;
    }
    high = it;
  }

  // Find first non-zero byte
  const skip = bytes.findIndex((v) => v !== 0);
  if (skip === -1) {
    return new Uint8Array([0]);
  }
  return new Uint8Array(bytes.slice(skip));
}

/**
 * Convert hex object ID to base36 (for URL subdomain)
 *
 * @example
 * objectIdToBase36('0x05fb8843a23017cbf1c907bd559a2d6191b77bc595d4c83853cca14cc784c0a8')
 * // → '5d8t4gd5q8x4xcfyctpygyr5pnk85x54o7ndeq2j4pg9l7rmw'
 */
export function objectIdToBase36(objectId: string): string {
  const hex = objectId.startsWith('0x') ? objectId.slice(2) : objectId;

  // Validate hex string
  if (!/^[0-9a-fA-F]+$/.test(hex)) {
    throw new Error(`Invalid hex string: ${objectId}`);
  }

  // Pad to 64 characters (32 bytes) if needed
  const paddedHex = hex.padStart(64, '0');

  // Convert hex to bytes
  const bytes = new Uint8Array(
    paddedHex.match(/.{2}/g)!.map((b) => parseInt(b, 16))
  );

  return bytesToBase36(bytes);
}

/**
 * Convert base36 subdomain to hex object ID
 *
 * @example
 * base36ToObjectId('5d8t4gd5q8x4xcfyctpygyr5pnk85x54o7ndeq2j4pg9l7rmw')
 * // → '0x05fb8843a23017cbf1c907bd559a2d6191b77bc595d4c83853cca14cc784c0a8'
 */
export function base36ToObjectId(base36: string): string {
  const bytes = base36ToBytes(base36);

  // Pad to 32 bytes
  const padded = new Uint8Array(32);
  padded.set(bytes, 32 - bytes.length);

  // Convert to hex
  const hex = Array.from(padded)
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');

  return '0x' + hex;
}

/**
 * Generate site URL from object ID
 */
export function getSiteUrl(objectId: string, portalDomain: string): string {
  const base36 = objectIdToBase36(objectId);
  return `https://${base36}.${portalDomain}`;
}
