@echo off
chcp 65001 >nul
cd /d "%~dp0"
where node >nul 2>nul || (echo Установите Node.js 22.12+ с https://nodejs.org & pause & exit /b 1)
if not exist node_modules (call npm ci || (pause & exit /b 1))
start "" http://localhost:5173
call npm run dev -- --host 127.0.0.1 --port 5173
pause
