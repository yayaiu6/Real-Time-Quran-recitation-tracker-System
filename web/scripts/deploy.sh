#!/bin/bash
set -e

cd "$(dirname "$0")/../.."

echo "========================================================"
echo "  Building and Deploying Quran Tarteel (quran-tarteel.pages.dev)"
echo "========================================================"

echo ""
echo "[1/2] Running production build..."
bash web/scripts/build.sh

echo ""
echo "[2/2] Deploying build/web to Cloudflare Pages project: quran-tarteel ..."
npx --yes wrangler pages deploy build/web --project-name=quran-tarteel --branch=main --commit-dirty=true

echo ""
echo "========================================================"
echo "  Deployment Succeeded!"
echo "  Live URL: https://quran-tarteel.pages.dev"
echo "========================================================"

