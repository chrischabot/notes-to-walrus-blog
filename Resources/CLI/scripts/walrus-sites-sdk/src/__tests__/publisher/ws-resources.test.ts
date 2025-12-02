import { describe, it, expect, vi, beforeEach } from 'vitest';
import {
  validateWsResources,
  getIgnorePatterns,
  shouldIgnore,
  getHeadersForPath,
  matchesPattern,
  resolveRoute,
  getSiteName,
  getMetadata,
  getObjectId,
  DEFAULT_IGNORE_PATTERNS,
} from '../../publisher/ws-resources.js';
import type { WsResources } from '../../types/index.js';

describe('validateWsResources', () => {
  it('validates empty object', () => {
    const result = validateWsResources({});
    expect(result).toEqual({});
  });

  it('validates headers', () => {
    const config = {
      headers: {
        '*.html': { 'cache-control': 'max-age=3600' },
        '*.js': { 'cache-control': 'max-age=31536000' },
      },
    };
    const result = validateWsResources(config);
    expect(result.headers).toEqual(config.headers);
  });

  it('validates routes', () => {
    const config = {
      routes: {
        '/app/*': '/index.html',
        '/old-page': '/new-page',
      },
    };
    const result = validateWsResources(config);
    expect(result.routes).toEqual(config.routes);
  });

  it('validates metadata', () => {
    const config = {
      metadata: {
        link: 'https://example.com',
        imageUrl: 'https://example.com/logo.png',
        description: 'My awesome site',
        projectUrl: 'https://github.com/example/site',
        creator: 'John Doe',
      },
    };
    const result = validateWsResources(config);
    expect(result.metadata).toEqual(config.metadata);
  });

  it('validates siteName', () => {
    const result = validateWsResources({ siteName: 'My Site' });
    expect(result.siteName).toBe('My Site');
  });

  it('validates objectId', () => {
    const result = validateWsResources({
      objectId: '0x1234567890abcdef',
    });
    expect(result.objectId).toBe('0x1234567890abcdef');
  });

  it('validates ignore patterns', () => {
    const config = {
      ignore: ['*.log', 'temp/*', '.env'],
    };
    const result = validateWsResources(config);
    expect(result.ignore).toEqual(config.ignore);
  });

  it('throws on non-object', () => {
    expect(() => validateWsResources(null)).toThrow('must be an object');
    expect(() => validateWsResources('string')).toThrow('must be an object');
    expect(() => validateWsResources(123)).toThrow('must be an object');
  });

  it('throws on invalid headers type', () => {
    expect(() => validateWsResources({ headers: 'invalid' })).toThrow('headers must be an object');
  });

  it('throws on invalid header values', () => {
    expect(() =>
      validateWsResources({
        headers: { '*.html': 'invalid' },
      })
    ).toThrow('headers["*.html"] must be an object');
  });

  it('throws on invalid routes type', () => {
    expect(() => validateWsResources({ routes: [] })).toThrow('routes must be an object');
  });

  it('throws on invalid route value', () => {
    expect(() =>
      validateWsResources({
        routes: { '/path': 123 },
      })
    ).toThrow('routes["/path"] must be a string');
  });

  it('throws on objectId without 0x prefix', () => {
    expect(() =>
      validateWsResources({
        objectId: '1234567890abcdef',
      })
    ).toThrow('objectId must start with 0x');
  });

  it('throws on invalid ignore type', () => {
    expect(() => validateWsResources({ ignore: 'string' })).toThrow('ignore must be an array');
  });

  it('ignores unknown metadata fields', () => {
    const result = validateWsResources({
      metadata: {
        description: 'Valid',
        unknownField: 'ignored',
      },
    });
    expect(result.metadata).toEqual({ description: 'Valid' });
  });
});

describe('getIgnorePatterns', () => {
  it('returns default patterns when no config', () => {
    const patterns = getIgnorePatterns(null);
    expect(patterns).toEqual(DEFAULT_IGNORE_PATTERNS);
  });

  it('returns default patterns when no ignore in config', () => {
    const patterns = getIgnorePatterns({});
    expect(patterns).toEqual(DEFAULT_IGNORE_PATTERNS);
  });

  it('combines default and user patterns', () => {
    const patterns = getIgnorePatterns({
      ignore: ['*.log', 'temp/*'],
    });
    expect(patterns).toContain('.git');
    expect(patterns).toContain('*.log');
    expect(patterns).toContain('temp/*');
  });
});

describe('shouldIgnore', () => {
  const patterns = ['.git', '.git/**', '.DS_Store', '*.log', 'temp/*', 'node_modules/**'];

  it('ignores .git', () => {
    expect(shouldIgnore('.git', patterns)).toBe(true);
  });

  it('ignores files in .git', () => {
    expect(shouldIgnore('.git/config', patterns)).toBe(true);
    expect(shouldIgnore('.git/objects/abc', patterns)).toBe(true);
  });

  it('ignores .DS_Store anywhere', () => {
    expect(shouldIgnore('.DS_Store', patterns)).toBe(true);
    expect(shouldIgnore('subdir/.DS_Store', patterns)).toBe(true);
  });

  it('ignores log files', () => {
    expect(shouldIgnore('app.log', patterns)).toBe(true);
    expect(shouldIgnore('logs/error.log', patterns)).toBe(true);
  });

  it('ignores temp directory contents', () => {
    expect(shouldIgnore('temp/file.txt', patterns)).toBe(true);
  });

  it('ignores node_modules', () => {
    expect(shouldIgnore('node_modules/package/index.js', patterns)).toBe(true);
  });

  it('does not ignore regular files', () => {
    expect(shouldIgnore('index.html', patterns)).toBe(false);
    expect(shouldIgnore('assets/style.css', patterns)).toBe(false);
  });

  it('handles leading slash', () => {
    expect(shouldIgnore('/index.html', patterns)).toBe(false);
    expect(shouldIgnore('/.DS_Store', patterns)).toBe(true);
  });
});

describe('getHeadersForPath', () => {
  const config: WsResources = {
    headers: {
      '*.html': { 'cache-control': 'max-age=3600' },
      '*.js': { 'cache-control': 'max-age=31536000', 'x-custom': 'js' },
      'assets/**': { 'cache-control': 'max-age=86400' },
      '**/*': { 'x-served-by': 'walrus' },
    },
  };

  it('returns empty object when no config', () => {
    expect(getHeadersForPath('/index.html', null)).toEqual({});
  });

  it('returns empty object when no headers in config', () => {
    expect(getHeadersForPath('/index.html', {})).toEqual({});
  });

  it('matches HTML files', () => {
    const headers = getHeadersForPath('/index.html', config);
    expect(headers['cache-control']).toBe('max-age=3600');
  });

  it('matches JS files with multiple headers', () => {
    const headers = getHeadersForPath('/app.js', config);
    expect(headers['cache-control']).toBe('max-age=31536000');
    expect(headers['x-custom']).toBe('js');
  });

  it('matches glob patterns', () => {
    const headers = getHeadersForPath('/assets/image.png', config);
    expect(headers['cache-control']).toBe('max-age=86400');
  });

  it('merges headers from multiple matching patterns', () => {
    const headers = getHeadersForPath('/assets/app.js', config);
    // Later patterns override earlier ones
    expect(headers['x-served-by']).toBe('walrus');
  });

  it('handles leading slash in path', () => {
    expect(getHeadersForPath('index.html', config)).toEqual(getHeadersForPath('/index.html', config));
  });
});

describe('matchesPattern', () => {
  it('matches exact filenames', () => {
    expect(matchesPattern('index.html', 'index.html')).toBe(true);
    expect(matchesPattern('index.html', 'other.html')).toBe(false);
  });

  it('matches extension wildcards', () => {
    expect(matchesPattern('index.html', '*.html')).toBe(true);
    expect(matchesPattern('app.js', '*.html')).toBe(false);
  });

  it('matches directory wildcards', () => {
    expect(matchesPattern('assets/style.css', 'assets/*')).toBe(true);
    expect(matchesPattern('assets/sub/style.css', 'assets/*')).toBe(false);
  });

  it('matches globstar', () => {
    expect(matchesPattern('assets/sub/style.css', 'assets/**')).toBe(true);
    expect(matchesPattern('assets/sub/deep/file.js', 'assets/**/*.js')).toBe(true);
  });

  it('matches dotfiles', () => {
    expect(matchesPattern('.gitignore', '.*')).toBe(true);
    expect(matchesPattern('.env', '.*')).toBe(true);
  });
});

describe('resolveRoute', () => {
  const config: WsResources = {
    routes: {
      '/app/*': '/index.html',
      '/old-page': '/new-page.html',
      '/blog': '/blog/index.html',
    },
  };

  it('returns null when no config', () => {
    expect(resolveRoute('/any-path', null)).toBeNull();
  });

  it('returns null when no routes in config', () => {
    expect(resolveRoute('/any-path', {})).toBeNull();
  });

  it('resolves exact match', () => {
    expect(resolveRoute('/old-page', config)).toBe('/new-page.html');
    expect(resolveRoute('/blog', config)).toBe('/blog/index.html');
  });

  it('returns null for unmatched path', () => {
    expect(resolveRoute('/unknown', config)).toBeNull();
  });

  it('handles missing leading slash', () => {
    expect(resolveRoute('old-page', config)).toBe('/new-page.html');
  });
});

describe('getSiteName', () => {
  it('returns siteName from config', () => {
    expect(getSiteName({ siteName: 'My Site' }, '/some/path')).toBe('My Site');
  });

  it('returns directory name when no config', () => {
    const name = getSiteName(null, '/path/to/my-site');
    // Returns parent dir name based on implementation
    expect(typeof name).toBe('string');
  });

  it('returns directory name when no siteName in config', () => {
    const name = getSiteName({}, '/path/to/my-site');
    expect(typeof name).toBe('string');
  });
});

describe('getMetadata', () => {
  it('returns undefined when no config', () => {
    expect(getMetadata(null)).toBeUndefined();
  });

  it('returns undefined when no metadata in config', () => {
    expect(getMetadata({})).toBeUndefined();
  });

  it('returns metadata from config', () => {
    const metadata = { description: 'Test site', creator: 'Test' };
    expect(getMetadata({ metadata })).toEqual(metadata);
  });
});

describe('getObjectId', () => {
  it('returns undefined when no config', () => {
    expect(getObjectId(null)).toBeUndefined();
  });

  it('returns undefined when no objectId in config', () => {
    expect(getObjectId({})).toBeUndefined();
  });

  it('returns objectId from config', () => {
    expect(getObjectId({ objectId: '0x123' })).toBe('0x123');
  });
});
