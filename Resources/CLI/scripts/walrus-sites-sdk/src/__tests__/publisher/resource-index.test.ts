import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { createResource, findResource, filterByContentType, filterByPattern } from '../../publisher/resource-index.js';
import type { ResourceDescriptor } from '../../types/index.js';

// Note: buildResourceIndex requires filesystem access, so we test it with mocks
// The other utility functions can be tested directly

describe('createResource', () => {
  it('creates resource with default content type', () => {
    const content = new TextEncoder().encode('Hello, World!');
    const resource = createResource('/index.html', content);

    expect(resource.path).toBe('/index.html');
    expect(resource.contentType).toBe('text/html');
    expect(resource.headers['content-type']).toBe('text/html');
    expect(resource.headers['content-encoding']).toBe('identity');
    expect(resource.unencodedSize).toBe(content.length);
    expect(resource.blobHashLe).toBeTypeOf('bigint');
  });

  it('adds leading slash if missing', () => {
    const content = new TextEncoder().encode('test');
    const resource = createResource('style.css', content);

    expect(resource.path).toBe('/style.css');
  });

  it('uses custom content type', () => {
    const content = new TextEncoder().encode('custom');
    const resource = createResource('/data', content, {
      contentType: 'application/custom',
    });

    expect(resource.contentType).toBe('application/custom');
    expect(resource.headers['content-type']).toBe('application/custom');
  });

  it('merges custom headers', () => {
    const content = new TextEncoder().encode('test');
    const resource = createResource('/index.html', content, {
      headers: {
        'cache-control': 'max-age=3600',
        'x-custom': 'value',
      },
    });

    expect(resource.headers['content-type']).toBe('text/html');
    expect(resource.headers['content-encoding']).toBe('identity');
    expect(resource.headers['cache-control']).toBe('max-age=3600');
    expect(resource.headers['x-custom']).toBe('value');
  });

  it('sets fullPath when provided', () => {
    const content = new TextEncoder().encode('test');
    const resource = createResource('/index.html', content, {
      fullPath: '/path/to/file.html',
    });

    expect(resource.fullPath).toBe('/path/to/file.html');
  });

  it('computes consistent hash for same content', () => {
    const content = new TextEncoder().encode('Consistent content');
    const resource1 = createResource('/file1.txt', content);
    const resource2 = createResource('/file2.txt', content);

    expect(resource1.blobHashLe).toBe(resource2.blobHashLe);
  });

  it('computes different hash for different content', () => {
    const resource1 = createResource('/file.txt', new TextEncoder().encode('Content A'));
    const resource2 = createResource('/file.txt', new TextEncoder().encode('Content B'));

    expect(resource1.blobHashLe).not.toBe(resource2.blobHashLe);
  });
});

describe('findResource', () => {
  const resources: ResourceDescriptor[] = [
    createResource('/index.html', new TextEncoder().encode('index')),
    createResource('/about.html', new TextEncoder().encode('about')),
    createResource('/assets/style.css', new TextEncoder().encode('css')),
    createResource('/assets/app.js', new TextEncoder().encode('js')),
  ];

  it('finds resource by exact path', () => {
    const found = findResource(resources, '/index.html');
    expect(found).toBeDefined();
    expect(found!.path).toBe('/index.html');
  });

  it('finds resource without leading slash', () => {
    const found = findResource(resources, 'about.html');
    expect(found).toBeDefined();
    expect(found!.path).toBe('/about.html');
  });

  it('finds nested resource', () => {
    const found = findResource(resources, '/assets/style.css');
    expect(found).toBeDefined();
    expect(found!.path).toBe('/assets/style.css');
  });

  it('returns undefined for non-existent path', () => {
    const found = findResource(resources, '/not-found.html');
    expect(found).toBeUndefined();
  });
});

describe('filterByContentType', () => {
  const resources: ResourceDescriptor[] = [
    createResource('/index.html', new TextEncoder().encode('html')),
    createResource('/about.html', new TextEncoder().encode('html')),
    createResource('/style.css', new TextEncoder().encode('css')),
    createResource('/app.js', new TextEncoder().encode('js')),
    createResource('/data.json', new TextEncoder().encode('{}')),
  ];

  it('filters HTML files', () => {
    const html = filterByContentType(resources, 'text/html');
    expect(html).toHaveLength(2);
    expect(html.every((r) => r.contentType === 'text/html')).toBe(true);
  });

  it('filters CSS files', () => {
    const css = filterByContentType(resources, 'text/css');
    expect(css).toHaveLength(1);
    expect(css[0].path).toBe('/style.css');
  });

  it('filters JS files', () => {
    const js = filterByContentType(resources, 'application/javascript');
    expect(js).toHaveLength(1);
    expect(js[0].path).toBe('/app.js');
  });

  it('returns empty array for non-existent type', () => {
    const result = filterByContentType(resources, 'image/png');
    expect(result).toHaveLength(0);
  });
});

describe('filterByPattern', () => {
  const resources: ResourceDescriptor[] = [
    createResource('/index.html', new TextEncoder().encode('html')),
    createResource('/about.html', new TextEncoder().encode('html')),
    createResource('/assets/style.css', new TextEncoder().encode('css')),
    createResource('/assets/images/logo.png', new TextEncoder().encode('png')),
    createResource('/assets/images/banner.jpg', new TextEncoder().encode('jpg')),
  ];

  it('filters by extension pattern', () => {
    const html = filterByPattern(resources, '*.html');
    expect(html).toHaveLength(2);
  });

  it('filters by directory pattern', () => {
    const assets = filterByPattern(resources, 'assets/*');
    expect(assets).toHaveLength(1); // Only style.css, not nested
    expect(assets[0].path).toBe('/assets/style.css');
  });

  it('filters by globstar pattern', () => {
    const allAssets = filterByPattern(resources, 'assets/**');
    expect(allAssets).toHaveLength(3);
  });

  it('filters by nested extension pattern', () => {
    const images = filterByPattern(resources, '**/*.png');
    expect(images).toHaveLength(1);
    expect(images[0].path).toBe('/assets/images/logo.png');
  });

  it('returns empty for non-matching pattern', () => {
    const result = filterByPattern(resources, '*.pdf');
    expect(result).toHaveLength(0);
  });
});

describe('content-types integration', () => {
  it('detects correct content types', () => {
    const testCases = [
      { path: '/index.html', expected: 'text/html' },
      { path: '/style.css', expected: 'text/css' },
      { path: '/app.js', expected: 'application/javascript' },
      { path: '/data.json', expected: 'application/json' },
      { path: '/image.png', expected: 'image/png' },
      { path: '/photo.jpg', expected: 'image/jpeg' },
      { path: '/icon.svg', expected: 'image/svg+xml' },
      { path: '/font.woff2', expected: 'font/woff2' },
      { path: '/unknown.xyz', expected: 'application/octet-stream' },
    ];

    for (const { path, expected } of testCases) {
      const resource = createResource(path, new TextEncoder().encode('test'));
      expect(resource.contentType).toBe(expected);
    }
  });
});
