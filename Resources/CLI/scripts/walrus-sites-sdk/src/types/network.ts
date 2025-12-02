/**
 * Network configuration for Sui and Walrus
 */
export interface NetworkConfig {
  /** Walrus Sites package ID on Sui */
  packageId: string;
  /** Sui RPC URL */
  rpcUrl: string;
  /** Sui GraphQL URL */
  graphqlUrl: string;
  /** Alias for graphqlUrl */
  graphQlUrl?: string;
  /** Walrus aggregator URL (for reading blobs) */
  aggregatorUrl: string;
  /** Walrus publisher URL (for storing blobs) */
  publisherUrl: string;
  /** Portal domain (e.g., 'walrus.site' or 'wal.app') */
  portalDomain: string;
  /** Whether base36 domain resolution is supported */
  b36DomainResolutionSupport: boolean;
  /** Optional premium RPC URLs for higher rate limits */
  premiumRpcUrls?: string[];
  /** Optional standard RPC URLs for fallback */
  standardRpcUrls?: string[];
  /** Hardcoded landing page object ID */
  landingPageObjectId?: string;
}

/**
 * Epoch specification for blob storage duration
 */
export interface EpochSpec {
  /** Number of epochs to store (or 'max' for maximum available) */
  epochs?: number | 'max';
  /** Specific epoch to end storage */
  endEpoch?: number;
  /** Earliest expiry time as ISO 8601 string */
  earliestExpiryTime?: string;
  /** Whether blobs should be permanent (non-deletable) */
  permanent?: boolean;
}

/**
 * Network type identifier
 */
export type NetworkType = 'testnet' | 'mainnet' | 'localnet';

/**
 * Pre-configured network settings
 */
export const NETWORKS: Record<NetworkType, NetworkConfig> = {
  testnet: {
    packageId: '0xf99aee9f21493e1590e7e5a9aea6f343a1f381031a04a732724871fc294be799',
    rpcUrl: 'https://fullnode.testnet.sui.io:443',
    graphqlUrl: 'https://graphql.testnet.sui.io/graphql',
    publisherUrl: 'https://publisher.walrus-testnet.walrus.space',
    aggregatorUrl: 'https://aggregator.walrus-testnet.walrus.space',
    portalDomain: 'walrus.site',
    b36DomainResolutionSupport: true,
  },
  mainnet: {
    packageId: '0x26eb7ee8688da02c5f671679524e379f0b837a12f1d1d799f255b7eea260ad27',
    rpcUrl: 'https://fullnode.mainnet.sui.io:443',
    graphqlUrl: 'https://graphql.mainnet.sui.io/graphql',
    publisherUrl: 'https://publisher.walrus.space',
    aggregatorUrl: 'https://aggregator.walrus.space',
    portalDomain: 'wal.app',
    b36DomainResolutionSupport: true,
  },
  localnet: {
    packageId: process.env.WALRUS_SITES_PACKAGE || '',
    rpcUrl: 'http://localhost:9000',
    graphqlUrl: 'http://localhost:9125/graphql',
    publisherUrl: 'http://localhost:31415',
    aggregatorUrl: 'http://localhost:31416',
    portalDomain: 'localhost:8080',
    b36DomainResolutionSupport: true,
  },
};

/**
 * Get network configuration by type
 */
export function getNetworkConfig(network: NetworkType | NetworkConfig): NetworkConfig {
  if (typeof network === 'string') {
    return NETWORKS[network];
  }
  return network;
}
