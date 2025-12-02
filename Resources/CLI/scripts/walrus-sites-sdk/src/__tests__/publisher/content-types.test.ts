import { describe, it, expect } from 'vitest';
import {
  CONTENT_TYPES,
  DEFAULT_CONTENT_TYPE,
  getContentType,
  isCompressible,
  isTextFile,
} from '../../publisher/content-types.js';

describe('CONTENT_TYPES', () => {
  it('has HTML types', () => {
    expect(CONTENT_TYPES['.html']).toBe('text/html');
    expect(CONTENT_TYPES['.htm']).toBe('text/html');
    expect(CONTENT_TYPES['.xhtml']).toBe('application/xhtml+xml');
  });

  it('has CSS type', () => {
    expect(CONTENT_TYPES['.css']).toBe('text/css');
  });

  it('has JavaScript types', () => {
    expect(CONTENT_TYPES['.js']).toBe('application/javascript');
    expect(CONTENT_TYPES['.mjs']).toBe('application/javascript');
    expect(CONTENT_TYPES['.cjs']).toBe('application/javascript');
  });

  it('has JSON types', () => {
    expect(CONTENT_TYPES['.json']).toBe('application/json');
    expect(CONTENT_TYPES['.jsonld']).toBe('application/ld+json');
    expect(CONTENT_TYPES['.map']).toBe('application/json');
  });

  it('has image types', () => {
    expect(CONTENT_TYPES['.png']).toBe('image/png');
    expect(CONTENT_TYPES['.jpg']).toBe('image/jpeg');
    expect(CONTENT_TYPES['.jpeg']).toBe('image/jpeg');
    expect(CONTENT_TYPES['.gif']).toBe('image/gif');
    expect(CONTENT_TYPES['.webp']).toBe('image/webp');
    expect(CONTENT_TYPES['.svg']).toBe('image/svg+xml');
    expect(CONTENT_TYPES['.ico']).toBe('image/x-icon');
    expect(CONTENT_TYPES['.avif']).toBe('image/avif');
  });

  it('has font types', () => {
    expect(CONTENT_TYPES['.woff']).toBe('font/woff');
    expect(CONTENT_TYPES['.woff2']).toBe('font/woff2');
    expect(CONTENT_TYPES['.ttf']).toBe('font/ttf');
    expect(CONTENT_TYPES['.otf']).toBe('font/otf');
  });

  it('has video types', () => {
    expect(CONTENT_TYPES['.mp4']).toBe('video/mp4');
    expect(CONTENT_TYPES['.webm']).toBe('video/webm');
    expect(CONTENT_TYPES['.mov']).toBe('video/quicktime');
  });

  it('has audio types', () => {
    expect(CONTENT_TYPES['.mp3']).toBe('audio/mpeg');
    expect(CONTENT_TYPES['.wav']).toBe('audio/wav');
    expect(CONTENT_TYPES['.ogg']).toBe('audio/ogg');
  });

  it('has document types', () => {
    expect(CONTENT_TYPES['.pdf']).toBe('application/pdf');
    expect(CONTENT_TYPES['.doc']).toBe('application/msword');
  });

  it('has WebAssembly type', () => {
    expect(CONTENT_TYPES['.wasm']).toBe('application/wasm');
  });

  it('has TypeScript types', () => {
    expect(CONTENT_TYPES['.ts']).toBe('text/typescript');
    expect(CONTENT_TYPES['.tsx']).toBe('text/typescript-jsx');
    expect(CONTENT_TYPES['.jsx']).toBe('text/javascript-jsx');
  });

  it('has archive types', () => {
    expect(CONTENT_TYPES['.zip']).toBe('application/zip');
    expect(CONTENT_TYPES['.gz']).toBe('application/gzip');
    expect(CONTENT_TYPES['.tar']).toBe('application/x-tar');
  });
});

describe('DEFAULT_CONTENT_TYPE', () => {
  it('is application/octet-stream', () => {
    expect(DEFAULT_CONTENT_TYPE).toBe('application/octet-stream');
  });
});

describe('getContentType', () => {
  it('returns correct type for known extensions', () => {
    expect(getContentType('index.html')).toBe('text/html');
    expect(getContentType('style.css')).toBe('text/css');
    expect(getContentType('app.js')).toBe('application/javascript');
    expect(getContentType('data.json')).toBe('application/json');
    expect(getContentType('logo.png')).toBe('image/png');
  });

  it('is case insensitive', () => {
    expect(getContentType('FILE.HTML')).toBe('text/html');
    expect(getContentType('Style.CSS')).toBe('text/css');
    expect(getContentType('IMAGE.PNG')).toBe('image/png');
  });

  it('handles paths with directories', () => {
    expect(getContentType('/path/to/index.html')).toBe('text/html');
    expect(getContentType('assets/images/logo.png')).toBe('image/png');
  });

  it('returns default for unknown extensions', () => {
    expect(getContentType('file.xyz')).toBe('application/octet-stream');
    expect(getContentType('file.unknown')).toBe('application/octet-stream');
  });

  it('returns default for files without extension', () => {
    expect(getContentType('Makefile')).toBe('application/octet-stream');
    expect(getContentType('LICENSE')).toBe('application/octet-stream');
  });

  it('handles double extensions', () => {
    expect(getContentType('file.tar.gz')).toBe('application/gzip');
    expect(getContentType('archive.min.js')).toBe('application/javascript');
  });

  it('handles special TypeScript video conflict', () => {
    // Both .ts (TypeScript) and .ts (MPEG transport stream) exist
    // This tests that .ts returns video/mp2t as defined in the map
    // Note: In the implementation, .ts maps to video/mp2t first, then text/typescript overwrites it
    // The actual behavior depends on object key order - TypeScript should win since it's defined later
    expect(getContentType('file.ts')).toBe('text/typescript');
  });
});

describe('isCompressible', () => {
  it('returns true for text types', () => {
    expect(isCompressible('text/html')).toBe(true);
    expect(isCompressible('text/css')).toBe(true);
    expect(isCompressible('text/plain')).toBe(true);
    expect(isCompressible('text/markdown')).toBe(true);
  });

  it('returns true for JSON', () => {
    expect(isCompressible('application/json')).toBe(true);
  });

  it('returns true for JavaScript', () => {
    expect(isCompressible('application/javascript')).toBe(true);
  });

  it('returns true for XML', () => {
    expect(isCompressible('application/xml')).toBe(true);
  });

  it('returns true for SVG', () => {
    expect(isCompressible('image/svg+xml')).toBe(true);
  });

  it('returns true for WASM', () => {
    expect(isCompressible('application/wasm')).toBe(true);
  });

  it('returns false for binary images', () => {
    expect(isCompressible('image/png')).toBe(false);
    expect(isCompressible('image/jpeg')).toBe(false);
    expect(isCompressible('image/gif')).toBe(false);
    expect(isCompressible('image/webp')).toBe(false);
  });

  it('returns false for fonts', () => {
    expect(isCompressible('font/woff')).toBe(false);
    expect(isCompressible('font/woff2')).toBe(false);
  });

  it('returns false for video', () => {
    expect(isCompressible('video/mp4')).toBe(false);
    expect(isCompressible('video/webm')).toBe(false);
  });

  it('returns false for audio', () => {
    expect(isCompressible('audio/mpeg')).toBe(false);
    expect(isCompressible('audio/ogg')).toBe(false);
  });

  it('returns false for octet-stream', () => {
    expect(isCompressible('application/octet-stream')).toBe(false);
  });
});

describe('isTextFile', () => {
  it('returns true for text files', () => {
    expect(isTextFile('index.html')).toBe(true);
    expect(isTextFile('style.css')).toBe(true);
    expect(isTextFile('readme.txt')).toBe(true);
    expect(isTextFile('notes.md')).toBe(true);
  });

  it('returns true for JSON files', () => {
    expect(isTextFile('data.json')).toBe(true);
    expect(isTextFile('package.json')).toBe(true);
  });

  it('returns true for JavaScript files', () => {
    expect(isTextFile('app.js')).toBe(true);
    expect(isTextFile('module.mjs')).toBe(true);
  });

  it('returns true for XML files', () => {
    expect(isTextFile('sitemap.xml')).toBe(true);
    // RSS has application/rss+xml which is not in the isTextFile check
    // but actual .xml files are text
  });

  it('returns true for SVG files', () => {
    expect(isTextFile('icon.svg')).toBe(true);
  });

  it('returns false for binary images', () => {
    expect(isTextFile('logo.png')).toBe(false);
    expect(isTextFile('photo.jpg')).toBe(false);
    expect(isTextFile('animation.gif')).toBe(false);
  });

  it('returns false for fonts', () => {
    expect(isTextFile('font.woff2')).toBe(false);
    expect(isTextFile('font.ttf')).toBe(false);
  });

  it('returns false for video', () => {
    expect(isTextFile('video.mp4')).toBe(false);
  });

  it('returns false for unknown extensions', () => {
    expect(isTextFile('file.xyz')).toBe(false);
  });
});
