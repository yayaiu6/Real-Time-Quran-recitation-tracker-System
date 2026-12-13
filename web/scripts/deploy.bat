@echo off
setlocal
cd /d "%~dp0\..\.."

echo ========================================================
echo   Building and Deploying Quran Tarteel (quran-tarteel.pages.dev)
echo ========================================================

echo.
echo [1/2] Running production build...
call web\scripts\build.bat
if %errorlevel% neq 0 (
    echo [ERROR] Build failed! Aborting deployment.
    exit /b %errorlevel%
)

echo.
echo [2/2] Deploying build\web to Cloudflare Pages project: quran-tarteel ...
call npx --yes wrangler pages deploy build\web --project-name=quran-tarteel --branch=main --commit-dirty=true

if %errorlevel% equ 0 (
    echo.
    echo ========================================================
    echo   Deployment Succeeded!
    echo   Live URL: https://quran-tarteel.pages.dev
    echo ========================================================
) else (
    echo.
    echo [ERROR] Deployment failed. If you are not logged in, run:
    echo   npx wrangler login
)

