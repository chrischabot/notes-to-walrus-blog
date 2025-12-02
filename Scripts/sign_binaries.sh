#!/bin/bash
# Sign all bundled CLI binaries for notarization
# This script is run as a post-build phase in Xcode

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Get the resources directory from Xcode build
if [ -n "$BUILT_PRODUCTS_DIR" ] && [ -n "$CONTENTS_FOLDER_PATH" ]; then
    RESOURCES_DIR="$BUILT_PRODUCTS_DIR/$CONTENTS_FOLDER_PATH/Resources/CLI"
else
    # Fallback for running outside Xcode
    RESOURCES_DIR="${1:-$(pwd)/Resources/CLI}"
fi

# Code signing identity (from Xcode or default)
SIGN_IDENTITY="${EXPANDED_CODE_SIGN_IDENTITY:-}"

if [ -z "$SIGN_IDENTITY" ]; then
    echo -e "${YELLOW}No code signing identity found, using ad-hoc signing${NC}"
    SIGN_IDENTITY="-"
fi

echo ""
echo "============================================"
echo "       Signing CLI Binaries"
echo "============================================"
echo ""
echo "Resources directory: $RESOURCES_DIR"
echo "Signing identity: $SIGN_IDENTITY"
echo ""

# Entitlements file for Node.js (needs JIT)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NODE_ENTITLEMENTS="$SCRIPT_DIR/node.entitlements"

# Function to sign a binary
sign_binary() {
    local binary="$1"
    local entitlements="${2:-}"
    local name=$(basename "$binary")

    if [ ! -f "$binary" ]; then
        echo -e "${YELLOW}Skipping (not found): $name${NC}"
        return 0
    fi

    echo -n "Signing $name... "

    # Remove extended attributes (quarantine, etc.)
    xattr -cr "$binary" 2>/dev/null || true

    # Sign with hardened runtime and optional entitlements
    local sign_cmd="codesign --force --sign $SIGN_IDENTITY --options runtime"
    if [ -n "$entitlements" ] && [ -f "$entitlements" ]; then
        sign_cmd="$sign_cmd --entitlements $entitlements"
    fi

    if $sign_cmd "$binary" 2>/dev/null; then
        echo -e "${GREEN}✓${NC}"
    else
        echo -e "${RED}✗ Failed${NC}"
        return 1
    fi
}

# Sign binaries in bin/
echo "Signing standalone binaries..."
if [ -d "$RESOURCES_DIR/bin" ]; then
    for binary in "$RESOURCES_DIR/bin/"*; do
        if [ -f "$binary" ] && [ -x "$binary" ]; then
            sign_binary "$binary"
        fi
    done
else
    echo -e "${YELLOW}bin/ directory not found, skipping${NC}"
fi

# Sign Node.js binaries for ARM64 (with JIT entitlements for the node binary)
echo ""
echo "Signing Node.js ARM64 binaries..."
if [ -d "$RESOURCES_DIR/node/arm64/bin" ]; then
    for binary in "$RESOURCES_DIR/node/arm64/bin/"*; do
        if [ -f "$binary" ]; then
            name=$(basename "$binary")
            if [ "$name" = "node" ]; then
                # Node.js needs JIT entitlements
                sign_binary "$binary" "$NODE_ENTITLEMENTS"
            else
                sign_binary "$binary"
            fi
        fi
    done
else
    echo -e "${YELLOW}node/arm64/bin/ directory not found, skipping${NC}"
fi

# Sign Node.js binaries for x86_64 (with JIT entitlements for the node binary)
echo ""
echo "Signing Node.js x86_64 binaries..."
if [ -d "$RESOURCES_DIR/node/x86_64/bin" ]; then
    for binary in "$RESOURCES_DIR/node/x86_64/bin/"*; do
        if [ -f "$binary" ]; then
            name=$(basename "$binary")
            if [ "$name" = "node" ]; then
                # Node.js needs JIT entitlements
                sign_binary "$binary" "$NODE_ENTITLEMENTS"
            else
                sign_binary "$binary"
            fi
        fi
    done
else
    echo -e "${YELLOW}node/x86_64/bin/ directory not found, skipping${NC}"
fi

# Sign any native modules in node_modules (like sharp)
echo ""
echo "Signing native Node.js modules..."
if [ -d "$RESOURCES_DIR/astro/node_modules" ]; then
    find "$RESOURCES_DIR/astro/node_modules" -name "*.node" -type f | while read module; do
        sign_binary "$module"
    done

    # Sign any .dylib files
    find "$RESOURCES_DIR/astro/node_modules" -name "*.dylib" -type f | while read dylib; do
        sign_binary "$dylib"
    done
fi

echo ""
echo "============================================"
echo "       Signing Complete"
echo "============================================"
echo ""

# Verify signatures
echo "Verifying signatures..."
VERIFY_FAILED=0

verify_signature() {
    local binary="$1"
    local name=$(basename "$binary")

    if codesign --verify --verbose "$binary" 2>/dev/null; then
        echo -e "${GREEN}✓ $name${NC}"
    else
        echo -e "${RED}✗ $name - signature invalid${NC}"
        VERIFY_FAILED=1
    fi
}

if [ -d "$RESOURCES_DIR/bin" ]; then
    for binary in "$RESOURCES_DIR/bin/"*; do
        if [ -f "$binary" ] && [ -x "$binary" ]; then
            verify_signature "$binary"
        fi
    done
fi

if [ $VERIFY_FAILED -eq 1 ]; then
    echo ""
    echo -e "${RED}Some binaries failed verification!${NC}"
    exit 1
fi

echo ""
echo -e "${GREEN}All binaries signed and verified successfully!${NC}"
