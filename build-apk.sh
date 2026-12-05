#!/usr/bin/env bash
set -e

# Цвета для красивого вывода
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

PROJECT_DIR="/home/anton/Рабочий стол/arena"
cd "$PROJECT_DIR"

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}  Arena Victrix — Автосборка Android APK ${NC}"
echo -e "${BLUE}========================================${NC}"

# 1. Проверка окружения
export ANDROID_HOME="${ANDROID_HOME:-/home/anton/Android/Sdk}"
export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-/home/anton/Android/Sdk}"
export PATH="$PATH:$ANDROID_HOME/platform-tools"

echo -e "\n${YELLOW}[1/4] Проверка окружения...${NC}"
if ! command -v node &> /dev/null; then
    echo -e "${RED}Ошибка: Node.js не найден!${NC}"
    exit 1
fi

if ! command -v java &> /dev/null; then
    echo -e "${RED}Ошибка: Java не найдена!${NC}"
    exit 1
fi

if [ ! -d "$ANDROID_HOME" ]; then
    echo -e "${RED}Ошибка: Android SDK не найден по пути $ANDROID_HOME!${NC}"
    exit 1
fi

echo -e "✔ Node.js: $(node -v)"
echo -e "✔ Java: $(java -version 2>&1 | head -n 1)"
echo -e "✔ Android SDK: $ANDROID_HOME"

# 2. Проверка зависимостей
echo -e "\n${YELLOW}[2/4] Проверка зависимостей (node_modules)...${NC}"
if [ ! -d "node_modules" ]; then
    echo "Установка зависимостей..."
    npm ci
else
    echo "Зависимости уже установлены."
fi

# 3. Сборка APK
echo -e "\n${YELLOW}[3/4] Сборка веб-части и сборка APK через Capacitor & Gradle...${NC}"
npm run android:apk

# 4. Проверка результата
APK_PATH="$PROJECT_DIR/release/arena-victrix-debug.apk"
if [ -f "$APK_PATH" ]; then
    APK_SIZE=$(du -h "$APK_PATH" | cut -f1)
    echo -e "\n${GREEN}========================================${NC}"
    echo -e "${GREEN}  ✔ Сборка успешно завершена!${NC}"
    echo -e "${GREEN}========================================${NC}"
    echo -e "Файл APK: ${BLUE}$APK_PATH${NC} (${APK_SIZE})"

    # Проверка подключенных устройств через ADB
    if command -v adb &> /dev/null; then
        DEVICES=$(adb devices 2>/dev/null | grep -w "device" | awk '{print $1}')
        if [ -n "$DEVICES" ]; then
            echo -e "\n${YELLOW}Найдено подключенное Android устройство:${NC} $DEVICES"
            echo -e "Для быстрой установки выполните:"
            echo -e "  ${GREEN}adb install -r \"$APK_PATH\"${NC}"
        fi
    fi
else
    echo -e "\n${RED}Ошибка: APK файл не найден по пути $APK_PATH${NC}"
    exit 1
fi
