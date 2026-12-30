@echo off
setlocal
cd /d "%~dp0\..\.."

echo === [1/4] Building Flutter Web App ===
call flutter pub get --enforce-lockfile
if errorlevel 1 exit /b 1
set "KEY_ARG="
if not "%QURANLAB_KEY_WEB%"=="" (
    set "KEY_ARG=%KEY_ARG% --dart-define=QURANLAB_KEY_WEB=%QURANLAB_KEY_WEB%"
)
if not "%QURANLAB_KEY%"=="" (
    set "KEY_ARG=%KEY_ARG% --dart-define=QURANLAB_KEY=%QURANLAB_KEY%"
) else if "%KEY_ARG%"=="" if exist quranlab.json (
    set "KEY_ARG=--dart-define-from-file=quranlab.json"
)
call flutter build web --no-pub --release --base-href "/" --pwa-strategy=none --no-web-resources-cdn --no-tree-shake-icons %KEY_ARG%
if errorlevel 1 exit /b 1

echo === [2/4] Configuring the Custom Service Worker ===
echo // Neutralized to protect custom sw.js > build\web\flutter_service_worker.js

echo === [4/5] Stamping Service Worker Cache Version ===
node web\scripts\update_cache_version.js

echo === [5/5] Setting Up Cloudflare Pages Artifacts ===
if exist web\cloudflare\_headers copy /Y web\cloudflare\_headers build\web\_headers >nul
if exist web\cloudflare\_redirects copy /Y web\cloudflare\_redirects build\web\_redirects >nul
if not exist functions mkdir functions
if not exist build\web\functions mkdir build\web\functions
if exist web\cloudflare\functions xcopy /E /I /Y web\cloudflare\functions functions >nul
if exist web\cloudflare\functions xcopy /E /I /Y web\cloudflare\functions build\web\functions >nul
if exist web\.well-known xcopy /E /I /Y web\.well-known build\web\.well-known >nul
if exist web\cloudflare\wrangler.toml copy /Y web\cloudflare\wrangler.toml build\web\wrangler.toml >nul
if exist build\web\assets\assets\pages.tar.xz del /f /q build\web\assets\assets\pages.tar.xz
if exist build\web\scripts rmdir /s /q build\web\scripts
if exist build\web\cloudflare rmdir /s /q build\web\cloudflare

echo === Build Complete! Output directory: build\web ===
