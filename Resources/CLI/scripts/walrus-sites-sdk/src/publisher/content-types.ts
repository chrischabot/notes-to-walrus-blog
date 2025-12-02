/**
 * Content type detection for resources
 *
 * Full MIME type map based on MDN and the Rust CLI implementation.
 */

import { extname } from 'node:path';

/**
 * MIME type mapping by file extension
 */
export const CONTENT_TYPES: Record<string, string> = {
  // HTML
  '.html': 'text/html',
  '.htm': 'text/html',
  '.xhtml': 'application/xhtml+xml',

  // CSS
  '.css': 'text/css',

  // JavaScript
  '.js': 'application/javascript',
  '.mjs': 'application/javascript',
  '.cjs': 'application/javascript',

  // JSON
  '.json': 'application/json',
  '.jsonld': 'application/ld+json',
  '.map': 'application/json',

  // XML
  '.xml': 'application/xml',
  '.xsl': 'application/xml',
  '.xslt': 'application/xslt+xml',
  '.rss': 'application/rss+xml',
  '.atom': 'application/atom+xml',

  // Text
  '.txt': 'text/plain',
  '.text': 'text/plain',
  '.md': 'text/markdown',
  '.markdown': 'text/markdown',
  '.csv': 'text/csv',
  '.tsv': 'text/tab-separated-values',
  '.yaml': 'text/yaml',
  '.yml': 'text/yaml',
  '.toml': 'text/plain',
  '.ini': 'text/plain',
  '.cfg': 'text/plain',
  '.conf': 'text/plain',
  '.log': 'text/plain',

  // Images
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.gif': 'image/gif',
  '.webp': 'image/webp',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.bmp': 'image/bmp',
  '.tiff': 'image/tiff',
  '.tif': 'image/tiff',
  '.avif': 'image/avif',
  '.heic': 'image/heic',
  '.heif': 'image/heif',
  '.apng': 'image/apng',

  // Fonts
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.eot': 'application/vnd.ms-fontobject',

  // Audio
  '.mp3': 'audio/mpeg',
  '.wav': 'audio/wav',
  '.ogg': 'audio/ogg',
  '.oga': 'audio/ogg',
  '.m4a': 'audio/mp4',
  '.aac': 'audio/aac',
  '.flac': 'audio/flac',
  '.opus': 'audio/opus',
  '.weba': 'audio/webm',
  '.mid': 'audio/midi',
  '.midi': 'audio/midi',

  // Video
  '.mp4': 'video/mp4',
  '.m4v': 'video/mp4',
  '.webm': 'video/webm',
  '.ogv': 'video/ogg',
  '.mov': 'video/quicktime',
  '.avi': 'video/x-msvideo',
  '.mkv': 'video/x-matroska',
  '.wmv': 'video/x-ms-wmv',
  '.flv': 'video/x-flv',
  '.3gp': 'video/3gpp',
  '.3g2': 'video/3gpp2',
  // Note: .ts is TypeScript (text/typescript below), not MPEG-2 transport stream
  '.m3u8': 'application/vnd.apple.mpegurl',
  '.mts': 'video/mp2t', // MPEG-2 transport stream uses .mts extension

  // Documents
  '.pdf': 'application/pdf',
  '.doc': 'application/msword',
  '.docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  '.xls': 'application/vnd.ms-excel',
  '.xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  '.ppt': 'application/vnd.ms-powerpoint',
  '.pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  '.odt': 'application/vnd.oasis.opendocument.text',
  '.ods': 'application/vnd.oasis.opendocument.spreadsheet',
  '.odp': 'application/vnd.oasis.opendocument.presentation',
  '.rtf': 'application/rtf',
  '.epub': 'application/epub+zip',

  // Archives
  '.zip': 'application/zip',
  '.gz': 'application/gzip',
  '.gzip': 'application/gzip',
  '.tar': 'application/x-tar',
  '.tgz': 'application/gzip',
  '.bz2': 'application/x-bzip2',
  '.xz': 'application/x-xz',
  '.7z': 'application/x-7z-compressed',
  '.rar': 'application/vnd.rar',

  // Web Assembly
  '.wasm': 'application/wasm',

  // Source code (served as text)
  '.c': 'text/x-c',
  '.cpp': 'text/x-c++',
  '.h': 'text/x-c',
  '.hpp': 'text/x-c++',
  '.java': 'text/x-java',
  '.py': 'text/x-python',
  '.rb': 'text/x-ruby',
  '.rs': 'text/x-rust',
  '.go': 'text/x-go',
  '.swift': 'text/x-swift',
  '.kt': 'text/x-kotlin',
  '.scala': 'text/x-scala',
  '.php': 'text/x-php',
  '.pl': 'text/x-perl',
  '.sh': 'text/x-shellscript',
  '.bash': 'text/x-shellscript',
  '.zsh': 'text/x-shellscript',
  '.fish': 'text/x-shellscript',
  '.ps1': 'text/x-powershell',
  '.bat': 'text/x-batch',
  '.cmd': 'text/x-batch',
  '.sql': 'text/x-sql',
  '.r': 'text/x-r',
  '.lua': 'text/x-lua',
  '.vim': 'text/x-vim',
  '.awk': 'text/x-awk',
  '.sed': 'text/x-sed',
  '.make': 'text/x-makefile',
  '.makefile': 'text/x-makefile',
  '.dockerfile': 'text/x-dockerfile',
  '.gitignore': 'text/plain',
  '.gitattributes': 'text/plain',
  '.editorconfig': 'text/plain',
  '.env': 'text/plain',

  // TypeScript/JSX/TSX
  '.ts': 'text/typescript',
  '.tsx': 'text/typescript-jsx',
  '.jsx': 'text/javascript-jsx',

  // Data formats
  '.graphql': 'application/graphql',
  '.gql': 'application/graphql',
  '.proto': 'text/x-protobuf',

  // Certificates
  '.pem': 'application/x-pem-file',
  '.crt': 'application/x-x509-ca-cert',
  '.cer': 'application/x-x509-ca-cert',
  '.der': 'application/x-x509-ca-cert',
  '.p12': 'application/x-pkcs12',
  '.pfx': 'application/x-pkcs12',

  // Other
  '.manifest': 'text/cache-manifest',
  '.webmanifest': 'application/manifest+json',
  '.ics': 'text/calendar',
  '.vcf': 'text/vcard',
  '.htc': 'text/x-component',
};

/**
 * Default content type for unknown extensions
 */
export const DEFAULT_CONTENT_TYPE = 'application/octet-stream';

/**
 * Get content type for a file
 *
 * @param filename - File name or path
 * @returns MIME type string
 */
export function getContentType(filename: string): string {
  const ext = extname(filename).toLowerCase();
  return CONTENT_TYPES[ext] || DEFAULT_CONTENT_TYPE;
}

/**
 * Check if a content type is compressible (for potential future encoding)
 *
 * @param contentType - MIME type
 * @returns true if the content type benefits from compression
 */
export function isCompressible(contentType: string): boolean {
  // Text-based types benefit from compression
  if (contentType.startsWith('text/')) return true;
  if (contentType.startsWith('application/json')) return true;
  if (contentType.startsWith('application/javascript')) return true;
  if (contentType.startsWith('application/xml')) return true;
  if (contentType === 'image/svg+xml') return true;
  if (contentType === 'application/wasm') return true;

  return false;
}

/**
 * Check if a file is a text file based on extension
 *
 * @param filename - File name or path
 * @returns true if the file is likely text
 */
export function isTextFile(filename: string): boolean {
  const contentType = getContentType(filename);
  return (
    contentType.startsWith('text/') ||
    contentType === 'application/json' ||
    contentType === 'application/javascript' ||
    contentType === 'application/xml' ||
    contentType === 'image/svg+xml'
  );
}
