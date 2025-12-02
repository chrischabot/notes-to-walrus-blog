#!/bin/bash
# Download Node.js for both architectures
# Note: We no longer bundle sui, walrus, or site-builder CLIs
# Instead, we use HTTP APIs and the @mysten/sui SDK via Node.js

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Configuration
RESOURCES_DIR="${SRCROOT:-$(pwd)}/Resources/CLI"
NODE_DIR="$RESOURCES_DIR/node"
SCRIPTS_DIR="$RESOURCES_DIR/scripts"
CONFIG_DIR="$RESOURCES_DIR/config"
LICENSES_DIR="$RESOURCES_DIR/LICENSES"

# Node.js LTS version
NODE_VERSION="20.10.0"

# Create directories
echo -e "${YELLOW}Creating directory structure...${NC}"
mkdir -p "$NODE_DIR/arm64/bin"
mkdir -p "$NODE_DIR/arm64/lib"
mkdir -p "$NODE_DIR/x86_64/bin"
mkdir -p "$NODE_DIR/x86_64/lib"
mkdir -p "$SCRIPTS_DIR"
mkdir -p "$CONFIG_DIR"
mkdir -p "$LICENSES_DIR"

# Function to download with progress
download() {
    local url="$1"
    local output="$2"
    echo -e "${YELLOW}Downloading: $(basename "$output")${NC}"
    curl -L --progress-bar -o "$output" "$url"
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ Downloaded: $(basename "$output")${NC}"
    else
        echo -e "${RED}✗ Failed to download: $(basename "$output")${NC}"
        return 1
    fi
}

# Function to make binary executable
make_executable() {
    chmod +x "$1"
    # Remove quarantine attribute if present
    xattr -d com.apple.quarantine "$1" 2>/dev/null || true
}

echo ""
echo "============================================"
echo "      Downloading Node.js Runtime"
echo "============================================"
echo ""
echo "Note: sui, walrus, and site-builder CLIs are NOT bundled."
echo "We use HTTP APIs and the @mysten/sui SDK instead."
echo ""

# Download Node.js
echo -e "${YELLOW}Downloading Node.js v$NODE_VERSION...${NC}"

NODE_BASE="https://nodejs.org/dist/v$NODE_VERSION"

# Download and extract ARM64
TEMP_DIR=$(mktemp -d)
download "$NODE_BASE/node-v$NODE_VERSION-darwin-arm64.tar.gz" "$TEMP_DIR/node-arm64.tar.gz"
tar -xzf "$TEMP_DIR/node-arm64.tar.gz" -C "$TEMP_DIR"
cp "$TEMP_DIR/node-v$NODE_VERSION-darwin-arm64/bin/node" "$NODE_DIR/arm64/bin/"
cp "$TEMP_DIR/node-v$NODE_VERSION-darwin-arm64/bin/npm" "$NODE_DIR/arm64/bin/"
cp "$TEMP_DIR/node-v$NODE_VERSION-darwin-arm64/bin/npx" "$NODE_DIR/arm64/bin/"
cp -r "$TEMP_DIR/node-v$NODE_VERSION-darwin-arm64/lib/node_modules" "$NODE_DIR/arm64/lib/"
make_executable "$NODE_DIR/arm64/bin/node"
make_executable "$NODE_DIR/arm64/bin/npm"
make_executable "$NODE_DIR/arm64/bin/npx"

# Download and extract x86_64
download "$NODE_BASE/node-v$NODE_VERSION-darwin-x64.tar.gz" "$TEMP_DIR/node-x64.tar.gz"
tar -xzf "$TEMP_DIR/node-x64.tar.gz" -C "$TEMP_DIR"
cp "$TEMP_DIR/node-v$NODE_VERSION-darwin-x64/bin/node" "$NODE_DIR/x86_64/bin/"
cp "$TEMP_DIR/node-v$NODE_VERSION-darwin-x64/bin/npm" "$NODE_DIR/x86_64/bin/"
cp "$TEMP_DIR/node-v$NODE_VERSION-darwin-x64/bin/npx" "$NODE_DIR/x86_64/bin/"
cp -r "$TEMP_DIR/node-v$NODE_VERSION-darwin-x64/lib/node_modules" "$NODE_DIR/x86_64/lib/"
make_executable "$NODE_DIR/x86_64/bin/node"
make_executable "$NODE_DIR/x86_64/bin/npm"
make_executable "$NODE_DIR/x86_64/bin/npx"

rm -rf "$TEMP_DIR"

# Create Walrus network config
echo ""
echo -e "${YELLOW}Creating configuration files...${NC}"

cat > "$CONFIG_DIR/networks.json" << 'EOF'
{
  "testnet": {
    "rpcUrl": "https://fullnode.testnet.sui.io:443",
    "graphqlUrl": "https://graphql.testnet.sui.io/graphql",
    "walrusPublisher": "https://publisher.walrus-testnet.walrus.space",
    "walrusAggregator": "https://aggregator.walrus-testnet.walrus.space",
    "walrusSitesPackage": "0xf99aee9f21493e1590e7e5a9aea6f343a1f381031a04a732724871fc294be799",
    "walrusSitesModule": "site"
  },
  "mainnet": {
    "rpcUrl": "https://fullnode.mainnet.sui.io:443",
    "graphqlUrl": "https://graphql.mainnet.sui.io/graphql",
    "walrusPublisher": "https://publisher.walrus.space",
    "walrusAggregator": "https://aggregator.walrus.space",
    "walrusSitesPackage": "0x26eb7ee8688da02c5f671679524e379f0b837a12f1d1d799f255b7eea260ad27",
    "walrusSitesModule": "site"
  }
}
EOF

# Create license files
echo ""
echo -e "${YELLOW}Creating license files...${NC}"

# MIT for Node.js
cat > "$LICENSES_DIR/MIT-NODEJS.txt" << 'EOF'
Node.js is licensed for use as follows:

"""
Copyright Node.js contributors. All rights reserved.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to
deal in the Software without restriction, including without limitation the
rights to use, copy, modify, merge, publish, distribute, sublicense, and/or
sell copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS
IN THE SOFTWARE.
"""
EOF

# NOTICE file
cat > "$LICENSES_DIR/NOTICE" << 'EOF'
Notes Publisher includes the following third-party components:

1. Node.js
   Copyright Node.js contributors
   Licensed under MIT License

2. @mysten/sui (Sui TypeScript SDK)
   Copyright Mysten Labs, Inc.
   Licensed under Apache License 2.0

3. Astro
   Copyright 2021 Fred K. Schott
   Licensed under MIT License

See individual license files for full terms.
EOF

echo ""
echo "============================================"
echo "          Download Summary"
echo "============================================"
echo ""
echo "Resources directory: $RESOURCES_DIR"
echo ""
echo "Node.js ARM64:"
ls -la "$NODE_DIR/arm64/bin"
echo ""
echo "Node.js x86_64:"
ls -la "$NODE_DIR/x86_64/bin"
echo ""
echo -e "${GREEN}✓ Node.js downloaded successfully!${NC}"
echo ""
echo "Next steps:"
echo "1. Run 'npm install' in Resources/CLI/scripts to install dependencies"
echo "2. Run 'xcodegen generate' to update the project"
echo "3. Restore entitlements after xcodegen"
echo "4. Build in Xcode (Cmd+B)"
