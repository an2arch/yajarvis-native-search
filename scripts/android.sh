#!/bin/sh
# Пакет для Станций на Android (Яндекс Станция 1): dist/jarvis-plugin-android-arm64.zip.
# Берётся готовый jarvis-plugin-arm64.zip, программа в нём заменяется сборкой под
# Android (bionic), остальной состав пакета не меняется.
#
#   sh scripts/android.sh путь/к/jarvis-plugin-arm64.zip
#
# Нужен Android NDK r25 или новее (ANDROID_NDK_HOME).
set -eu
src=${1:?использование: sh scripts/android.sh jarvis-plugin-arm64.zip}
src=$(cd "$(dirname "$src")" && pwd)/$(basename "$src")
out=${2:-dist/jarvis-plugin-android-arm64.zip}
mkdir -p "$(dirname "$out")"
out=$(cd "$(dirname "$out")" && pwd)/$(basename "$out")
[ "$src" != "$out" ] || { echo "Для Android ZIP нужен отдельный путь" >&2; exit 1; }
cd "$(dirname "$0")/.."
ndk=${ANDROID_NDK_HOME:-${ANDROID_NDK_LATEST_HOME:?нужен Android NDK r25 или новее: задайте ANDROID_NDK_HOME}}
set -- "$ndk"/toolchains/llvm/prebuilt/*/bin/aarch64-linux-android23-clang
[ "$#" -eq 1 ] && [ -x "$1" ] || { echo "Не найден компилятор Android API 23 в $ndk" >&2; exit 1; }
bin=$(dirname "$1")
export ANDROID_NDK_HOME="$ndk" ANDROID_NDK_ROOT="$ndk" ANDROID_PLATFORM=android-23
# CMake выбирает компиляторы через toolchain-файл NDK.
export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$bin/aarch64-linux-android23-clang"
rustup target list --installed | grep -qx aarch64-linux-android || rustup target add aarch64-linux-android
# Подключаем C++ runtime статически, чтобы не класть libc++_shared.so в ZIP.
export BORING_BSSL_RUST_CPPLIB=c++_static
cargo rustc --locked --release --target aarch64-linux-android --target-dir target -- -C link-arg=-lc++abi
python3 - "$src" "$out" <<'PY'
import json
import sys
import zipfile
from pathlib import Path

src, out = sys.argv[1:]
manifest = json.loads(Path("plugin.json").read_text(encoding="utf-8"))
binary = "target/aarch64-linux-android/release/native-search"
with zipfile.ZipFile(src) as old:
    if json.loads(old.read("plugin.json")) != manifest or manifest["main"] not in old.namelist():
        sys.exit("Манифест или точка входа исходного ZIP не совпадает с текущей версией")
    manifest["arch"] = "android-arm64"
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as new:
        for item in old.infolist():
            if item.filename == "plugin.json":
                new.writestr(item, json.dumps(manifest, ensure_ascii=False, indent=2))
            elif item.filename == manifest["main"]:
                new.write(binary, item.filename)
            else:
                new.writestr(item, old.read(item))
PY
echo "$out"
