/**
 * Result of fetching a resource from portal
 */
export interface PortalFetchResult {
  /** Resource body */
  body: ArrayBuffer;
  /** HTTP headers */
  headers: Headers;
  /** Site object ID */
  objectId: string;
  /** Object version */
  objectVersion: string;
  /** Blob or patch ID used to fetch */
  blobOrPatchId: string;
  /** Whether this is a 404 page */
  is404?: boolean;
}

/**
 * Domain resolution result
 */
export interface ResolveResult {
  /** Resolved site object ID (hex) */
  objectId: string;
  /** How the domain was resolved */
  resolvedFrom: 'b36' | 'suins' | 'hardcoded';
}

/**
 * Redirect response from portal
 */
export interface RedirectResponse {
  /** Redirect status code */
  status: 301 | 302 | 307 | 308;
  /** Redirect location */
  location: string;
}

/**
 * HTTP error from portal
 */
export interface HttpError {
  /** HTTP status code */
  status: number;
  /** Error code (optional) */
  code?: string;
  /** Error message */
  message: string;
}

/**
 * Error codes for portal operations
 */
export const PortalErrorCodes = {
  /** Domain not found in resolution */
  DOMAIN_NOT_FOUND: 'DOMAIN_NOT_FOUND',
  /** Resource not found at path */
  RESOURCE_NOT_FOUND: 'RESOURCE_NOT_FOUND',
  /** Integrity check failed */
  INTEGRITY_CHECK_FAILED: 'INTEGRITY_CHECK_FAILED',
  /** Request blocked by blocklist */
  BLOCKLIST_DENIED: 'BLOCKLIST_DENIED',
  /** SuiNS lookup failed */
  SUINS_LOOKUP_FAILED: 'SUINS_LOOKUP_FAILED',
  /** Aggregator error */
  AGGREGATOR_ERROR: 'AGGREGATOR_ERROR',
  /** Site object fetch failed */
  SITE_FETCH_FAILED: 'SITE_FETCH_FAILED',
} as const;

/**
 * Routes mapping from site object
 */
export interface Routes {
  /** Route pattern to resource path mapping */
  routes: Map<string, string>;
}

/**
 * Blocklist configuration
 */
export interface Blocklist {
  /** Blocked object IDs */
  objectIds?: Set<string>;
  /** Blocked domains */
  domains?: Set<string>;
  /** Check if a domain/object is blocked */
  isBlocked(identifier: string): boolean;
}

/**
 * Allowlist configuration
 */
export interface Allowlist {
  /** Allowed object IDs (if set, only these are allowed) */
  objectIds?: Set<string>;
  /** Allowed domains (if set, only these are allowed) */
  domains?: Set<string>;
  /** Check if a domain/object is allowed */
  isAllowed(identifier: string): boolean;
}

/**
 * Create a blocklist from sets
 */
export function createBlocklist(
  objectIds?: Set<string>,
  domains?: Set<string>
): Blocklist {
  return {
    objectIds,
    domains,
    isBlocked(identifier: string): boolean {
      return (
        (objectIds?.has(identifier) ?? false) ||
        (domains?.has(identifier) ?? false)
      );
    },
  };
}

/**
 * Create an allowlist from sets
 */
export function createAllowlist(
  objectIds?: Set<string>,
  domains?: Set<string>
): Allowlist {
  return {
    objectIds,
    domains,
    isAllowed(identifier: string): boolean {
      // If neither set, allow all
      if (!objectIds && !domains) return true;
      return (
        (objectIds?.has(identifier) ?? false) ||
        (domains?.has(identifier) ?? false)
      );
    },
  };
}

/**
 * RPC selector for load balancing
 */
export interface RpcSelector {
  /** Get next RPC URL */
  getUrl(): string;
  /** Report failure for current URL */
  reportFailure(url: string): void;
  /** Report success for current URL */
  reportSuccess(url: string): void;
}

/**
 * Default RPC selector that round-robins URLs
 */
export class DefaultRpcSelector implements RpcSelector {
  private index = 0;

  constructor(private readonly urls: string[]) {
    if (urls.length === 0) {
      throw new Error('At least one RPC URL is required');
    }
  }

  getUrl(): string {
    const url = this.urls[this.index];
    this.index = (this.index + 1) % this.urls.length;
    return url;
  }

  reportFailure(_url: string): void {
    // Simple round-robin doesn't track failures
  }

  reportSuccess(_url: string): void {
    // Simple round-robin doesn't track success
  }
}
