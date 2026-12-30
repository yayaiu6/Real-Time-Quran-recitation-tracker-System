#!/bin/bash
set -e

# Always run from repository root, regardless of the caller's working directory
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../.."

# Git Bash rewrites / arguments into Windows paths; keep CLI flags POSIX-safe.
export MSYS_NO_PATHCONV=1

echo "=== [1/4] Installing Flutter & Building Web App ==="
if ! command -v flutter &> /dev/null; then
    echo "Installing Flutter SDK (Stable)..."
    git config --global --add safe.directory "*" || true
    git clone https://github.com/flutter/flutter.git -b stable --depth 1 "$HOME/flutter"
    export PATH="$HOME/flutter/bin:$PATH"
    git config --global --add safe.directory "$HOME/flutter" || true
    flutter config --no-analytics
fi

flutter pub get --enforce-lockfile
KEY_ARGS=()
if [ -n "${QURANLAB_KEY_WEB:-}" ]; then
  KEY_ARGS+=(--dart-define="QURANLAB_KEY_WEB=${QURANLAB_KEY_WEB}")
fi
if [ -n "${QURANLAB_KEY:-}" ]; then
  KEY_ARGS+=(--dart-define="QURANLAB_KEY=${QURANLAB_KEY}")
elif [ -f quranlab.json ] && [ ${#KEY_ARGS[@]} -eq 0 ]; then
  KEY_ARGS+=(--dart-define-from-file=quranlab.json)
fi
flutter build web --no-pub --release --base-href "/" --pwa-strategy=none --no-web-resources-cdn --no-tree-shake-icons "${KEY_ARGS[@]}"

echo "=== [2/4] Configuring the Custom Service Worker ==="
# Neutralize Flutter's default unregistering service worker stub to protect custom sw.js
echo "// Neutralized to protect custom sw.js" > build/web/flutter_service_worker.js

# Downlevel JS for broad device and mobile browser compatibility
for f in "build/web/flutter_bootstrap.js" "build/web/flutter.js"; do
  [ -f "$f" ] && npx --yes esbuild "$f" --target=es2018 --outfile="$f" --allow-overwrite 2>/dev/null || true
done

echo "=== [3/4] Stamping Service Worker Cache Version ==="
node web/scripts/update_cache_version.js

echo "=== [4/4] Setting Up Cloudflare Pages Artifacts ==="
cp web/cloudflare/_headers build/web/_headers 2>/dev/null || true
cp web/cloudflare/_redirects build/web/_redirects 2>/dev/null || true

# Provide all Cloudflare Pages Functions & .well-known files to root and output dir
mkdir -p functions build/web/functions build/web/.well-known
cp -R web/cloudflare/functions/* functions/ 2>/dev/null || true
cp -R web/cloudflare/functions/* build/web/functions/ 2>/dev/null || true
cp -R web/.well-known/* build/web/.well-known/ 2>/dev/null || true
cp web/cloudflare/wrangler.toml build/web/wrangler.toml 2>/dev/null || true
rm -rf build/web/scripts build/web/cloudflare build/web/assets/assets/pages.tar.xz 2>/dev/null || true

echo "=== Build Complete! Deploy directory: build/web ==="
