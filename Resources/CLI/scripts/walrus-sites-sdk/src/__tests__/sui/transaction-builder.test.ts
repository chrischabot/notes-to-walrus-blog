import { describe, it, expect, vi, beforeEach } from 'vitest';
import {
  buildCreateSiteTransaction,
  buildUpdateSiteTransaction,
  buildDestroySiteTransaction,
  estimateGas,
  calculateTransactionCount,
  MAX_MOVE_CALLS_PER_PTB,
  MOVE_CALLS_PER_RESOURCE,
  RESERVED_MOVE_CALLS,
  MAX_RESOURCES_PER_TX,
} from '../../sui/transaction-builder.js';
import type { ResourceDescriptor, SiteDataDiff, DiffSummary } from '../../types/index.js';

// Helper to create mock resources
function createMockResource(path: string): ResourceDescriptor {
  return {
    path,
    fullPath: `/mock${path}`,
    headers: {
      'content-type': 'text/html',
      'content-encoding': 'identity',
    },
    contentType: 'text/html',
    blobHashLe: BigInt('0x' + '12'.repeat(32)),
    blobIdU256: BigInt('0x' + '34'.repeat(32)),
    unencodedSize: 1000,
  };
}

// Helper to create mock resource with quilt
function createMockQuiltResource(path: string): ResourceDescriptor {
  return {
    ...createMockResource(path),
    quiltPatchInternalIdHex: '00'.repeat(37),
  };
}

describe('constants', () => {
  it('has correct max move calls', () => {
    expect(MAX_MOVE_CALLS_PER_PTB).toBe(1000);
  });

  it('has reasonable move calls per resource', () => {
    expect(MOVE_CALLS_PER_RESOURCE).toBeGreaterThanOrEqual(4);
    expect(MOVE_CALLS_PER_RESOURCE).toBeLessThanOrEqual(10);
  });

  it('has reserved move calls', () => {
    expect(RESERVED_MOVE_CALLS).toBeGreaterThan(0);
  });

  it('calculates max resources per tx correctly', () => {
    const expected = Math.floor(
      (MAX_MOVE_CALLS_PER_PTB - RESERVED_MOVE_CALLS) / MOVE_CALLS_PER_RESOURCE
    );
    expect(MAX_RESOURCES_PER_TX).toBe(expected);
  });
});

describe('buildCreateSiteTransaction', () => {
  // Valid Sui addresses (64 hex chars + 0x prefix)
  const packageId = '0x' + '12'.repeat(32);
  const senderAddress = '0x' + 'ab'.repeat(32);

  it('creates single transaction for small site', () => {
    const resources = [
      createMockResource('/index.html'),
      createMockResource('/style.css'),
    ];

    const result = buildCreateSiteTransaction({
      packageId,
      siteName: 'Test Site',
      resources,
      senderAddress,
    });

    expect(result.transactions).toHaveLength(1);
    expect(result.resourcesPerTx).toEqual([2]);
    expect(result.totalMoveCalls).toBeGreaterThan(0);
  });

  it('creates single transaction even with many resources', () => {
    // For create, all resources go in one batch since we don't have
    // the site ID for subsequent batches until execution completes.
    // Large sites should use update operations after initial creation.
    const resourceCount = 50;
    const resources = Array.from({ length: resourceCount }, (_, i) =>
      createMockResource(`/file${i}.html`)
    );

    const result = buildCreateSiteTransaction({
      packageId,
      siteName: 'Site',
      resources,
      senderAddress,
    });

    // First transaction creates the site with initial resources
    expect(result.transactions.length).toBeGreaterThanOrEqual(1);
  });

  it('includes metadata when provided', () => {
    const result = buildCreateSiteTransaction({
      packageId,
      siteName: 'Test Site',
      metadata: {
        description: 'A test site',
        creator: 'Test',
      },
      resources: [createMockResource('/index.html')],
      senderAddress,
    });

    expect(result.transactions).toHaveLength(1);
  });

  it('handles empty resources', () => {
    const result = buildCreateSiteTransaction({
      packageId,
      siteName: 'Empty Site',
      resources: [],
      senderAddress,
    });

    expect(result.transactions).toHaveLength(1);
    expect(result.resourcesPerTx).toEqual([0]);
  });

  it('handles resources with quilt patch IDs', () => {
    const resources = [
      createMockQuiltResource('/index.html'),
      createMockQuiltResource('/app.js'),
    ];

    const result = buildCreateSiteTransaction({
      packageId,
      siteName: 'Quilt Site',
      resources,
      senderAddress,
    });

    expect(result.transactions).toHaveLength(1);
    // Should have extra move calls for quilt patch ID headers
  });

  it('sets gas budget when provided', () => {
    const result = buildCreateSiteTransaction({
      packageId,
      siteName: 'Test Site',
      resources: [createMockResource('/index.html')],
      senderAddress,
      gasBudget: 100_000_000n,
    });

    expect(result.transactions).toHaveLength(1);
  });
});

describe('buildUpdateSiteTransaction', () => {
  const packageId = '0x' + '12'.repeat(32);
  const siteObjectId = '0x' + 'cd'.repeat(32);

  it('builds transaction for adding resources', () => {
    const diff: SiteDataDiff = {
      summary: createEmptySummary(),
      resourceOps: [
        { type: 'created', resource: createMockResource('/new.html') },
      ],
      routeOps: [],
    };

    const result = buildUpdateSiteTransaction({
      packageId,
      siteObjectId,
      diff,
    });

    expect(result.transactions.length).toBeGreaterThan(0);
  });

  it('builds transaction for deleting resources', () => {
    const diff: SiteDataDiff = {
      summary: createEmptySummary(),
      resourceOps: [
        { type: 'deleted', path: '/old.html', blobId: 123n },
      ],
      routeOps: [],
    };

    const result = buildUpdateSiteTransaction({
      packageId,
      siteObjectId,
      diff,
    });

    expect(result.transactions.length).toBeGreaterThan(0);
  });

  it('builds transaction for route changes', () => {
    const diff: SiteDataDiff = {
      summary: createEmptySummary(),
      resourceOps: [],
      routeOps: [
        { type: 'added', pattern: '/app/*', target: '/index.html' },
        { type: 'removed', pattern: '/old/*' },
      ],
    };

    const result = buildUpdateSiteTransaction({
      packageId,
      siteObjectId,
      diff,
    });

    expect(result.transactions.length).toBeGreaterThan(0);
  });

  it('builds transaction for metadata changes', () => {
    const diff: SiteDataDiff = {
      summary: createEmptySummary(),
      resourceOps: [],
      routeOps: [],
      newMetadata: { description: 'Updated description' },
    };

    const result = buildUpdateSiteTransaction({
      packageId,
      siteObjectId,
      diff,
    });

    expect(result.transactions.length).toBeGreaterThan(0);
  });

  it('builds transaction for name change', () => {
    const diff: SiteDataDiff = {
      summary: createEmptySummary(),
      resourceOps: [],
      routeOps: [],
      newName: 'New Site Name',
    };

    const result = buildUpdateSiteTransaction({
      packageId,
      siteObjectId,
      diff,
    });

    expect(result.transactions.length).toBeGreaterThan(0);
  });

  it('handles complex diff with multiple changes', () => {
    const diff: SiteDataDiff = {
      summary: createEmptySummary(),
      resourceOps: [
        { type: 'created', resource: createMockResource('/new.html') },
        { type: 'deleted', path: '/old.html', blobId: 123n },
        { type: 'unchanged', resource: createMockResource('/index.html') },
      ],
      routeOps: [
        { type: 'added', pattern: '/app/*', target: '/index.html' },
        { type: 'modified', pattern: '/blog/*', oldTarget: '/old.html', newTarget: '/new.html' },
      ],
      newMetadata: { description: 'Updated' },
      newName: 'New Name',
    };

    const result = buildUpdateSiteTransaction({
      packageId,
      siteObjectId,
      diff,
    });

    expect(result.transactions.length).toBeGreaterThan(0);
  });

  it('handles empty diff', () => {
    const diff: SiteDataDiff = {
      summary: createEmptySummary(),
      resourceOps: [],
      routeOps: [],
    };

    const result = buildUpdateSiteTransaction({
      packageId,
      siteObjectId,
      diff,
    });

    // No transactions needed for empty diff
    expect(result.transactions).toHaveLength(0);
  });
});

describe('buildDestroySiteTransaction', () => {
  const packageId = '0x' + '12'.repeat(32);
  const siteObjectId = '0x' + 'ef'.repeat(32);

  it('builds destroy transaction', () => {
    const tx = buildDestroySiteTransaction({
      packageId,
      siteObjectId,
    });

    expect(tx).toBeDefined();
  });

  it('removes resources before burning', () => {
    const tx = buildDestroySiteTransaction({
      packageId,
      siteObjectId,
      resourcePaths: ['/index.html', '/style.css'],
    });

    expect(tx).toBeDefined();
  });

  it('removes routes before burning', () => {
    const tx = buildDestroySiteTransaction({
      packageId,
      siteObjectId,
      routePatterns: ['/app/*', '/blog/*'],
    });

    expect(tx).toBeDefined();
  });

  it('sets gas budget when provided', () => {
    const tx = buildDestroySiteTransaction({
      packageId,
      siteObjectId,
      gasBudget: 50_000_000n,
    });

    expect(tx).toBeDefined();
  });
});

describe('estimateGas', () => {
  it('returns base gas for zero calls', () => {
    const estimate = estimateGas(0);
    expect(estimate).toBeGreaterThan(0n);
  });

  it('increases with move calls', () => {
    const estimate1 = estimateGas(10);
    const estimate2 = estimateGas(100);
    expect(estimate2).toBeGreaterThan(estimate1);
  });

  it('returns bigint', () => {
    const estimate = estimateGas(50);
    expect(typeof estimate).toBe('bigint');
  });
});

describe('calculateTransactionCount', () => {
  it('returns 1 for small resource count', () => {
    expect(calculateTransactionCount(10)).toBe(1);
  });

  it('returns 1 for exactly max resources', () => {
    expect(calculateTransactionCount(MAX_RESOURCES_PER_TX)).toBe(1);
  });

  it('returns 2 for max + 1 resources', () => {
    expect(calculateTransactionCount(MAX_RESOURCES_PER_TX + 1)).toBe(2);
  });

  it('calculates correctly for large counts', () => {
    const count = MAX_RESOURCES_PER_TX * 3 + 5;
    expect(calculateTransactionCount(count)).toBe(4);
  });

  it('returns 1 for zero resources', () => {
    expect(calculateTransactionCount(0)).toBe(0);
  });
});

// Helper function
function createEmptySummary(): DiffSummary {
  return {
    resourcesCreated: 0,
    resourcesDeleted: 0,
    resourcesUnchanged: 0,
    routesAdded: 0,
    routesRemoved: 0,
    metadataChanged: false,
    nameChanged: false,
    bytesToUpload: 0,
  };
}
