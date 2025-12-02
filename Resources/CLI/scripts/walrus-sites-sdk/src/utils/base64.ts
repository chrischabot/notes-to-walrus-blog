/**
 * Base64 and Base64URL encoding utilities for Walrus blob IDs
 *
 * Walrus blob IDs are base64url-encoded 32-byte values.
 * The Move contract expects blob_id as u256.
 */

/**
 * Decode base64url string to bytes
 */
export function base64urlToBytes(str: string): Uint8Array {
  // Convert base64url to base64
  const base64 = str.replace(/-/g, '+').replace(/_/g, '/');

  // Add padding if needed
  const padded = base64.padEnd(base64.length + ((4 - (base64.length % 4)) % 4), '=');

  // Decode using Buffer (Node.js) or atob (browser)
  if (typeof Buffer !== 'undefined') {
    return new Uint8Array(Buffer.from(padded, 'base64'));
  } else {
    const binary = atob(padded);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i++) {
      bytes[i] = binary.charCodeAt(i);
    }
    return bytes;
  }
}

/**
 * Encode bytes to base64url string
 */
export function bytesToBase64url(bytes: Uint8Array): string {
  let base64: string;

  if (typeof Buffer !== 'undefined') {
    base64 = Buffer.from(bytes).toString('base64');
  } else {
    let binary = '';
    for (const byte of bytes) {
      binary += String.fromCharCode(byte);
    }
    base64 = btoa(binary);
  }

  // Convert base64 to base64url (remove padding, replace chars)
  return base64.replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

/**
 * Encode bytes to standard base64 string
 */
export function bytesToBase64(bytes: Uint8Array): string {
  if (typeof Buffer !== 'undefined') {
    return Buffer.from(bytes).toString('base64');
  } else {
    let binary = '';
    for (const byte of bytes) {
      binary += String.fromCharCode(byte);
    }
    return btoa(binary);
  }
}

/**
 * Decode standard base64 string to bytes
 */
export function base64ToBytes(str: string): Uint8Array {
  if (typeof Buffer !== 'undefined') {
    return new Uint8Array(Buffer.from(str, 'base64'));
  } else {
    const binary = atob(str);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i++) {
      bytes[i] = binary.charCodeAt(i);
    }
    return bytes;
  }
}

/**
 * Convert Walrus blob ID (base64url) to u256 bigint
 *
 * The Move contract expects blob_id as u256 (big-endian).
 */
export function blobIdToU256(blobId: string): bigint {
  const bytes = base64urlToBytes(blobId);

  // Pad to 32 bytes if needed
  const padded = new Uint8Array(32);
  if (bytes.length <= 32) {
    padded.set(bytes, 32 - bytes.length);
  } else {
    padded.set(bytes.slice(0, 32));
  }

  // Convert to big-endian u256
  let hex = '0x';
  for (const byte of padded) {
    hex += byte.toString(16).padStart(2, '0');
  }
  return BigInt(hex);
}

/**
 * Convert u256 bigint to Walrus blob ID (base64url)
 */
export function u256ToBlobId(value: bigint): string {
  // Convert to 32-byte hex string
  const hex = value.toString(16).padStart(64, '0');

  // Convert hex to bytes
  const bytes = new Uint8Array(32);
  for (let i = 0; i < 32; i++) {
    bytes[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  }

  return bytesToBase64url(bytes);
}

/**
 * Convert bigint to bytes (big-endian)
 */
export function bigIntToBytes(value: bigint, length: number): Uint8Array {
  const hex = value.toString(16).padStart(length * 2, '0');
  const bytes = new Uint8Array(length);
  for (let i = 0; i < length; i++) {
    bytes[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  }
  return bytes;
}

/**
 * Convert bytes to bigint (big-endian)
 */
export function bytesToBigInt(bytes: Uint8Array): bigint {
  let hex = '0x';
  for (const byte of bytes) {
    hex += byte.toString(16).padStart(2, '0');
  }
  return BigInt(hex);
}
