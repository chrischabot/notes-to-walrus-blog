/**
 * Workspace resources configuration loader (ws-resources.json)
 *
 * Handles loading, validation, and pattern matching for site configuration.
 */

import { readFile } from 'node:fs/promises';
import { join, dirname, resolve } from 'node:path';
import { minimatch } from 'minimatch';
import type { WsResources, Metadata } from '../types/index.js';

/**
 * Default filename for workspace resources config
 */
export const WS_RESOURCES_FILENAME = 'ws-resources.json';

/**
 * Default ignore patterns (always ignored)
 */
export const DEFAULT_IGNORE_PATTERNS = [
  '.git',
  '.git/**',
  '.gitignore',
  '.DS_Store',
  '**/.DS_Store',
  'node_modules',
  'node_modules/**',
  WS_RESOURCES_FILENAME,
];

/**
 * Load ws-resources.json from a directory
 *
 * @param directory - Directory containing ws-resources.json
 * @returns Parsed config or null if not found
 */
export async function loadWsResources(directory: string): Promise<WsResources | null> {
  const configPath = join(directory, WS_RESOURCES_FILENAME);

  try {
    const content = await readFile(configPath, 'utf-8');
    const config = JSON.parse(content) as WsResources;
    return validateWsResources(config);
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code === 'ENOENT') {
      return null;
    }
    throw new Error(`Failed to load ${WS_RESOURCES_FILENAME}: ${(error as Error).message}`);
  }
}

/**
 * Validate and normalize ws-resources config
 *
 * @param config - Raw config object
 * @returns Validated config
 */
export function validateWsResources(config: unknown): WsResources {
  if (typeof config !== 'object' || config === null) {
    throw new Error('ws-resources.json must be an object');
  }

  const raw = config as Record<string, unknown>;
  const result: WsResources = {};

  // Validate headers
  if (raw.headers !== undefined) {
    if (typeof raw.headers !== 'object' || raw.headers === null) {
      throw new Error('headers must be an object');
    }
    result.headers = {};
    for (const [pattern, headers] of Object.entries(raw.headers)) {
      if (typeof headers !== 'object' || headers === null) {
        throw new Error(`headers["${pattern}"] must be an object`);
      }
      result.headers[pattern] = {};
      for (const [key, value] of Object.entries(headers)) {
        if (typeof value !== 'string') {
          throw new Error(`headers["${pattern}"]["${key}"] must be a string`);
        }
        result.headers[pattern][key] = value;
      }
    }
  }

  // Validate routes
  if (raw.routes !== undefined) {
    if (typeof raw.routes !== 'object' || raw.routes === null || Array.isArray(raw.routes)) {
      throw new Error('routes must be an object');
    }
    result.routes = {};
    for (const [pattern, target] of Object.entries(raw.routes)) {
      if (typeof target !== 'string') {
        throw new Error(`routes["${pattern}"] must be a string`);
      }
      result.routes[pattern] = target;
    }
  }

  // Validate metadata
  if (raw.metadata !== undefined) {
    if (typeof raw.metadata !== 'object' || raw.metadata === null) {
      throw new Error('metadata must be an object');
    }
    const meta = raw.metadata as Record<string, unknown>;
    result.metadata = {};
    const metadataFields: Array<keyof Metadata> = [
      'link',
      'imageUrl',
      'description',
      'projectUrl',
      'creator',
    ];
    for (const field of metadataFields) {
      if (meta[field] !== undefined) {
        if (typeof meta[field] !== 'string') {
          throw new Error(`metadata.${field} must be a string`);
        }
        result.metadata[field] = meta[field] as string;
      }
    }
  }

  // Validate siteName
  if (raw.siteName !== undefined) {
    if (typeof raw.siteName !== 'string') {
      throw new Error('siteName must be a string');
    }
    result.siteName = raw.siteName;
  }

  // Validate objectId
  if (raw.objectId !== undefined) {
    if (typeof raw.objectId !== 'string') {
      throw new Error('objectId must be a string');
    }
    if (!raw.objectId.startsWith('0x')) {
      throw new Error('objectId must start with 0x');
    }
    result.objectId = raw.objectId;
  }

  // Validate ignore
  if (raw.ignore !== undefined) {
    if (!Array.isArray(raw.ignore)) {
      throw new Error('ignore must be an array');
    }
    for (let i = 0; i < raw.ignore.length; i++) {
      if (typeof raw.ignore[i] !== 'string') {
        throw new Error(`ignore[${i}] must be a string`);
      }
    }
    result.ignore = raw.ignore as string[];
  }

  return result;
}

/**
 * Get effective ignore patterns (user patterns + defaults)
 *
 * @param config - Workspace config
 * @returns Combined ignore patterns
 */
export function getIgnorePatterns(config: WsResources | null): string[] {
  const userPatterns = config?.ignore ?? [];
  return [...DEFAULT_IGNORE_PATTERNS, ...userPatterns];
}

/**
 * Check if a path should be ignored
 *
 * @param relativePath - Path relative to site root
 * @param patterns - Ignore patterns
 * @returns true if path should be ignored
 */
export function shouldIgnore(relativePath: string, patterns: string[]): boolean {
  // Normalize path (remove leading slash if present)
  const normalized = relativePath.startsWith('/') ? relativePath.slice(1) : relativePath;

  for (const pattern of patterns) {
    if (minimatch(normalized, pattern, { dot: true })) {
      return true;
    }
    // Also check basename for simple patterns like '.DS_Store'
    const basename = normalized.split('/').pop() || '';
    if (minimatch(basename, pattern, { dot: true })) {
      return true;
    }
  }
  return false;
}

/**
 * Get headers for a resource path
 *
 * @param resourcePath - URL path (e.g., "/index.html")
 * @param config - Workspace config
 * @returns Merged headers from all matching patterns
 */
export function getHeadersForPath(
  resourcePath: string,
  config: WsResources | null
): Record<string, string> {
  const headers: Record<string, string> = {};

  if (!config?.headers) {
    return headers;
  }

  // Normalize path (remove leading slash for matching)
  const normalized = resourcePath.startsWith('/') ? resourcePath.slice(1) : resourcePath;

  // Apply headers from matching patterns (later patterns override earlier)
  for (const [pattern, patternHeaders] of Object.entries(config.headers)) {
    if (matchesPattern(normalized, pattern)) {
      Object.assign(headers, patternHeaders);
    }
  }

  return headers;
}

/**
 * Check if a path matches a pattern
 *
 * Supports glob patterns like "*.html" for all HTML files,
 * globstar patterns for recursive matching, and directory patterns.
 *
 * @param path - Path to check
 * @param pattern - Glob pattern
 * @returns true if matches
 */
export function matchesPattern(path: string, pattern: string): boolean {
  return minimatch(path, pattern, { dot: true });
}

/**
 * Resolve a route target to an actual resource path
 *
 * @param requestPath - Requested URL path
 * @param config - Workspace config
 * @returns Resolved path or null if no route matches
 */
export function resolveRoute(requestPath: string, config: WsResources | null): string | null {
  if (!config?.routes) {
    return null;
  }

  // Normalize request path
  const normalized = requestPath.startsWith('/') ? requestPath : '/' + requestPath;

  // Check exact match first
  if (config.routes[normalized]) {
    return config.routes[normalized];
  }

  // Check pattern matches
  for (const [pattern, target] of Object.entries(config.routes)) {
    if (matchesPattern(normalized.slice(1), pattern)) {
      return target;
    }
  }

  return null;
}

/**
 * Get site name from config or directory name
 *
 * @param config - Workspace config
 * @param directory - Site directory path
 * @returns Site name
 */
export function getSiteName(config: WsResources | null, directory: string): string {
  if (config?.siteName) {
    return config.siteName;
  }
  // Use directory basename as default
  const resolved = resolve(directory);
  return dirname(resolved).split('/').pop() || 'site';
}

/**
 * Get metadata from config
 *
 * @param config - Workspace config
 * @returns Metadata or undefined
 */
export function getMetadata(config: WsResources | null): Metadata | undefined {
  return config?.metadata;
}

/**
 * Get persisted object ID for updates
 *
 * @param config - Workspace config
 * @returns Object ID or undefined
 */
export function getObjectId(config: WsResources | null): string | undefined {
  return config?.objectId;
}
