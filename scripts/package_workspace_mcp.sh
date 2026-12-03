#!/bin/bash
set -eu
mcp="$1/Contents/Resources/workspace-mcp"
mkdir -p "$mcp"
cp scripts/workspace-mcp/{bridge.mjs,package.json,package-lock.json} "$mcp/"
npm ci --prefix "$mcp" --ignore-scripts --no-audit --no-fund
