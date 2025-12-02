/**
 * Resource indexer for site publishing
 *
 * Scans a directory and builds resource descriptors for all files.
 */

import { readdir, readFile } from 'node:fs/promises';
import { join, posix } from 'node:path';
import type { ResourceDescriptor, WsResources } from '../types/index.js';
import { getContentType } from './content-types.js';
import {
  loadWsResources,
  getIgnorePatterns,
  shouldIgnore,
  getHeadersForPath,
  getSiteName,
  getMetadata,
  getObjectId,
} from './ws-resources.js';
import { computeBlobHashLe } from '../utils/hash.js';

/**
 * Options for building resource index
 */
export interface IndexOptions {
  /** Custom ws-resources config (overrides loading from directory) */
  config?: WsResources;
  /** Whether to compute hashes (default: true) */
  computeHashes?: boolean;
  /** Whether to generate directory listings (default: false) */
  listDirectory?: boolean;
}

/**
 * Result of indexing a directory
 */
export interface IndexResult {
  /** Site name */
  siteName: string;
  /** Site metadata */
  metadata?: import('../types/index.js').Metadata;
  /** Persisted object ID (for updates) */
  objectId?: string;
  /** Resource descriptors */
  resources: ResourceDescriptor[];
  /** Total size in bytes */
  totalSize: number;
  /** File count */
  fileCount: number;
  /** Loaded ws-resources config */
  config: WsResources | null;
}

/**
 * Build resource index from a directory
 *
 * @param directory - Root directory to scan
 * @param options - Indexing options
 * @returns Index result with all resources
 */
export async function buildResourceIndex(
  directory: string,
  options: IndexOptions = {}
): Promise<IndexResult> {
  const { computeHashes = true, listDirectory = false } = options;

  // Load config
  const config = options.config ?? (await loadWsResources(directory));
  const ignorePatterns = getIgnorePatterns(config);

  // Scan directory
  const resources: ResourceDescriptor[] = [];
  let totalSize = 0;

  await scanDirectory(directory, '', ignorePatterns, async (fullPath, relativePath) => {
    const content = await readFile(fullPath);
    const urlPath = '/' + relativePath;
    const contentType = getContentType(relativePath);

    // Get headers from config + add content-type and content-encoding
    const headers: Record<string, string> = {
      'content-type': contentType,
      'content-encoding': 'identity',
      ...getHeadersForPath(urlPath, config),
    };

    const resource: ResourceDescriptor = {
      path: urlPath,
      fullPath,
      headers,
      contentType,
      blobHashLe: computeHashes ? computeBlobHashLe(content) : 0n,
      unencodedSize: content.length,
    };

    resources.push(resource);
    totalSize += content.length;
  });

  // Sort resources by path for deterministic order
  resources.sort((a, b) => a.path.localeCompare(b.path));

  // Generate directory listings if requested
  if (listDirectory) {
    generateDirectoryListings(resources, config);
  }

  return {
    siteName: getSiteName(config, directory),
    metadata: getMetadata(config),
    objectId: getObjectId(config),
    resources,
    totalSize,
    fileCount: resources.length,
    config,
  };
}

/**
 * Recursively scan a directory
 *
 * @param baseDir - Base directory path
 * @param relativePath - Current relative path from base
 * @param ignorePatterns - Patterns to ignore
 * @param onFile - Callback for each file
 */
async function scanDirectory(
  baseDir: string,
  relativePath: string,
  ignorePatterns: string[],
  onFile: (fullPath: string, relativePath: string) => Promise<void>
): Promise<void> {
  const currentDir = join(baseDir, relativePath);
  const entries = await readdir(currentDir, { withFileTypes: true });

  for (const entry of entries) {
    const entryRelativePath = relativePath ? posix.join(relativePath, entry.name) : entry.name;

    // Check if should ignore
    if (shouldIgnore(entryRelativePath, ignorePatterns)) {
      continue;
    }

    const fullPath = join(baseDir, entryRelativePath);

    if (entry.isDirectory()) {
      await scanDirectory(baseDir, entryRelativePath, ignorePatterns, onFile);
    } else if (entry.isFile()) {
      await onFile(fullPath, entryRelativePath);
    }
    // Skip symlinks and other special files
  }
}

/**
 * Generate directory listing index.html files
 *
 * For directories without index.html, creates a listing page.
 *
 * @param resources - Existing resources
 * @param config - Workspace config
 */
function generateDirectoryListings(
  resources: ResourceDescriptor[],
  _config: WsResources | null
): void {
  // Build directory tree
  const directories = new Map<string, ResourceDescriptor[]>();
  const indexFiles = new Set<string>();

  for (const resource of resources) {
    const parts = resource.path.split('/').filter(Boolean);
    const filename = parts.pop()!;
    const dirPath = '/' + parts.join('/');

    // Track index files
    if (filename === 'index.html') {
      indexFiles.add(dirPath || '/');
    }

    // Add to directory
    if (!directories.has(dirPath || '/')) {
      directories.set(dirPath || '/', []);
    }
    directories.get(dirPath || '/')!.push(resource);
  }

  // Generate listings for directories without index.html
  for (const [dirPath, files] of directories) {
    if (indexFiles.has(dirPath)) {
      continue;
    }

    const indexPath = dirPath === '/' ? '/index.html' : dirPath + '/index.html';
    const title = dirPath === '/' ? 'Index' : dirPath.split('/').pop() || 'Index';

    const html = generateListingHtml(title, dirPath, files);
    const content = new TextEncoder().encode(html);

    resources.push({
      path: indexPath,
      fullPath: '', // Virtual file
      headers: {
        'content-type': 'text/html',
        'content-encoding': 'identity',
      },
      contentType: 'text/html',
      blobHashLe: computeBlobHashLe(content),
      unencodedSize: content.length,
    });
  }
}

/**
 * Generate HTML for directory listing
 *
 * @param title - Page title
 * @param dirPath - Directory path
 * @param files - Files in directory
 * @returns HTML content
 */
function generateListingHtml(title: string, dirPath: string, files: ResourceDescriptor[]): string {
  const items = files
    .map((f) => {
      const name = f.path.split('/').pop()!;
      const href = f.path;
      const size = formatSize(f.unencodedSize);
      return `    <li><a href="${href}">${escapeHtml(name)}</a> <span class="size">(${size})</span></li>`;
    })
    .join('\n');

  const parentLink =
    dirPath !== '/'
      ? `<p><a href="${dirPath.split('/').slice(0, -1).join('/') || '/'}">..</a></p>`
      : '';

  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Index of ${escapeHtml(dirPath)}</title>
  <style>
    body { font-family: system-ui, sans-serif; max-width: 800px; margin: 40px auto; padding: 0 20px; }
    h1 { border-bottom: 1px solid #ddd; padding-bottom: 10px; }
    ul { list-style: none; padding: 0; }
    li { padding: 8px 0; border-bottom: 1px solid #eee; }
    a { color: #0066cc; text-decoration: none; }
    a:hover { text-decoration: underline; }
    .size { color: #666; font-size: 0.9em; }
  </style>
</head>
<body>
  <h1>Index of ${escapeHtml(title)}</h1>
  ${parentLink}
  <ul>
${items}
  </ul>
</body>
</html>`;
}

/**
 * Format file size for display
 */
function formatSize(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
  if (bytes < 1024 * 1024 * 1024) return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
  return `${(bytes / (1024 * 1024 * 1024)).toFixed(1)} GB`;
}

/**
 * Escape HTML special characters
 */
function escapeHtml(str: string): string {
  return str
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

/**
 * Create a resource descriptor from content
 *
 * @param path - URL path
 * @param content - File content
 * @param options - Optional overrides
 * @returns Resource descriptor
 */
export function createResource(
  path: string,
  content: Uint8Array,
  options: {
    contentType?: string;
    headers?: Record<string, string>;
    fullPath?: string;
  } = {}
): ResourceDescriptor {
  const urlPath = path.startsWith('/') ? path : '/' + path;
  const contentType = options.contentType ?? getContentType(path);

  return {
    path: urlPath,
    fullPath: options.fullPath ?? '',
    headers: {
      'content-type': contentType,
      'content-encoding': 'identity',
      ...options.headers,
    },
    contentType,
    blobHashLe: computeBlobHashLe(content),
    unencodedSize: content.length,
  };
}

/**
 * Find a resource by path
 *
 * @param resources - Resource list
 * @param path - URL path to find
 * @returns Resource or undefined
 */
export function findResource(
  resources: ResourceDescriptor[],
  path: string
): ResourceDescriptor | undefined {
  const normalized = path.startsWith('/') ? path : '/' + path;
  return resources.find((r) => r.path === normalized);
}

/**
 * Get resources by content type
 *
 * @param resources - Resource list
 * @param contentType - Content type to filter by
 * @returns Matching resources
 */
export function filterByContentType(
  resources: ResourceDescriptor[],
  contentType: string
): ResourceDescriptor[] {
  return resources.filter((r) => r.contentType === contentType);
}

/**
 * Get resources by glob pattern
 *
 * @param resources - Resource list
 * @param pattern - Glob pattern
 * @returns Matching resources
 */
export function filterByPattern(
  resources: ResourceDescriptor[],
  pattern: string
): ResourceDescriptor[] {
  const { minimatch } = require('minimatch');
  return resources.filter((r) => {
    const path = r.path.startsWith('/') ? r.path.slice(1) : r.path;
    return minimatch(path, pattern, { dot: true });
  });
}
