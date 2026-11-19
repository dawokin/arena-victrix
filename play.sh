#!/usr/bin/env bash
cd "$(dirname "$0")"
command -v node >/dev/null || { echo "Установите Node.js 22.12+"; exit 1; }
[ -d node_modules ] || npm ci || exit 1
(sleep 3; xdg-open http://localhost:5173 2>/dev/null || open http://localhost:5173 2>/dev/null) &
npm run dev -- --host 127.0.0.1 --port 5173
