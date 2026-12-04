@echo off
chcp 65001 >nul
title Gemini - yueji
cd /d D:\yueji
echo [1/2] Working dir: %CD%
echo [2/2] Starting Gemini CLI. Choose: Sign in with Google
echo.
"D:\npm-global\gemini.cmd"
echo.
echo [Gemini exited] Press any key to close.
pause >nul
