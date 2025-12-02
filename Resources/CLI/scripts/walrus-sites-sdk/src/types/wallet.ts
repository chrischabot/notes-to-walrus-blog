/**
 * Wallet adapter interface for transaction signing
 */
export interface WalletAdapter {
  /** Sui address */
  readonly address: string;

  /**
   * Sign a transaction
   * @param txBytes - Serialized transaction bytes
   * @returns Signature string
   */
  signTransaction(txBytes: Uint8Array): Promise<string>;
}

/**
 * zkLogin proof points
 */
export interface ZkProofPoints {
  a: string[];
  b: string[][];
  c: string[];
}

/**
 * zkLogin ISS base64 details
 */
export interface IssBase64Details {
  indexMod4: number;
  value: string;
}

/**
 * zkLogin proof data from Enoki
 */
export interface ZkProofData {
  /** Proof points */
  proofPoints: ZkProofPoints;
  /** ISS base64 details */
  issBase64Details: IssBase64Details;
  /** Header base64 */
  headerBase64: string;
  /** Address seed */
  addressSeed: string;
}

/**
 * zkLogin credentials for signing
 */
export interface ZkLoginCredentials {
  /** JWT token from Apple Sign-In */
  jwt: string;
  /** User salt from Enoki */
  salt: string;
  /** Maximum epoch for signature validity */
  maxEpoch: number;
  /** Ephemeral private key (base64) */
  ephemeralPrivateKey: string;
  /** zkProof from Enoki */
  zkProof: ZkProofData;
}

/**
 * Session data for zkLogin
 */
export interface ZkLoginSession {
  /** Sui address */
  address: string;
  /** zkLogin credentials */
  credentials: ZkLoginCredentials;
}
