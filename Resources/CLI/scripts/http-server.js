#!/usr/bin/env node
/**
 * Simple HTTP Server for Notes Publisher Preview
 *
 * This script serves static files from a directory.
 * It's called from Swift via the bundled Node.js runtime.
 *
 * Usage: node http-server.js <startPort> <directory>
 *
 * The server will try ports starting from <startPort> up to startPort+25.
 * On success, outputs JSON: {"status":"started","port":<actualPort>,"directory":"..."}
 */

import { createServer } from 'http';
import { readFile, stat } from 'fs/promises';
import { join, extname } from 'path';

// MIME types for common file extensions
const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.gif': 'image/gif',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.webp': 'image/webp',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.ttf': 'font/ttf',
  '.eot': 'application/vnd.ms-fontobject',
  '.otf': 'font/otf',
  '.xml': 'application/xml',
  '.txt': 'text/plain; charset=utf-8',
  '.md': 'text/markdown; charset=utf-8',
  '.pdf': 'application/pdf',
  '.zip': 'application/zip',
  '.wasm': 'application/wasm',
};

function getMimeType(filePath) {
  const ext = extname(filePath).toLowerCase();
  return MIME_TYPES[ext] || 'application/octet-stream';
}

async function serveFile(res, filePath, baseDir) {
  // Normalize and resolve the path
  let resolvedPath = join(baseDir, filePath);

  try {
    let fileStat = await stat(resolvedPath);

    // If it's a directory, try to serve index.html
    if (fileStat.isDirectory()) {
      resolvedPath = join(resolvedPath, 'index.html');
      fileStat = await stat(resolvedPath);
    }

    if (!fileStat.isFile()) {
      res.writeHead(404, { 'Content-Type': 'text/plain' });
      res.end('Not Found');
      return;
    }

    const content = await readFile(resolvedPath);
    const mimeType = getMimeType(resolvedPath);

    res.writeHead(200, {
      'Content-Type': mimeType,
      'Content-Length': content.length,
      'Cache-Control': 'no-cache',
    });
    res.end(content);
  } catch (err) {
    if (err.code === 'ENOENT') {
      // Try serving index.html for SPA routing (if the path doesn't have an extension)
      if (!extname(filePath) && filePath !== '/') {
        try {
          const indexPath = join(baseDir, 'index.html');
          const content = await readFile(indexPath);
          res.writeHead(200, {
            'Content-Type': 'text/html; charset=utf-8',
            'Content-Length': content.length,
            'Cache-Control': 'no-cache',
          });
          res.end(content);
          return;
        } catch {
          // Fall through to 404
        }
      }
      res.writeHead(404, { 'Content-Type': 'text/plain' });
      res.end('Not Found');
    } else {
      res.writeHead(500, { 'Content-Type': 'text/plain' });
      res.end('Internal Server Error');
    }
  }
}

function tryListen(server, port, maxPort, directory) {
  return new Promise((resolve, reject) => {
    if (port > maxPort) {
      reject(new Error(`No available port found in range ${maxPort - 25}-${maxPort}`));
      return;
    }

    const onError = (err) => {
      if (err.code === 'EADDRINUSE') {
        // Port in use, try next one
        server.removeListener('error', onError);
        resolve(tryListen(server, port + 1, maxPort, directory));
      } else {
        reject(err);
      }
    };

    server.once('error', onError);

    server.listen(port, '127.0.0.1', () => {
      server.removeListener('error', onError);
      // Output JSON for the Swift side to parse - this is the actual port we're using
      console.log(JSON.stringify({ status: 'started', port, directory }));
      resolve(port);
    });
  });
}

async function main() {
  const args = process.argv.slice(2);

  if (args.length < 2 || args[0] === '--help') {
    console.log(`
Simple HTTP Server for Notes Publisher

Usage: node http-server.js <startPort> <directory>

Arguments:
  startPort  Starting port number (will try up to startPort+25 if in use)
  directory  Directory to serve files from

Example:
  node http-server.js 3000 /path/to/dist
    `);
    process.exit(args[0] === '--help' ? 0 : 1);
  }

  const startPort = parseInt(args[0], 10);
  const directory = args[1];

  if (isNaN(startPort) || startPort < 1 || startPort > 65535) {
    console.error(JSON.stringify({ status: 'error', message: 'Invalid port number' }));
    process.exit(1);
  }

  const maxPort = Math.min(startPort + 25, 65535);

  const server = createServer(async (req, res) => {
    const url = new URL(req.url, `http://localhost:${startPort}`);
    const filePath = decodeURIComponent(url.pathname);

    // Only handle GET requests
    if (req.method !== 'GET') {
      res.writeHead(405, { 'Content-Type': 'text/plain' });
      res.end('Method Not Allowed');
      return;
    }

    await serveFile(res, filePath, directory);
  });

  try {
    await tryListen(server, startPort, maxPort, directory);
  } catch (err) {
    console.error(JSON.stringify({ status: 'error', message: err.message }));
    process.exit(1);
  }

  // Handle graceful shutdown
  process.on('SIGTERM', () => {
    server.close(() => process.exit(0));
  });

  process.on('SIGINT', () => {
    server.close(() => process.exit(0));
  });
}

main();
