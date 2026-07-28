{ pkgs ? import <nixpkgs> { } }:
let
  androidComposition = pkgs.androidenv.composeAndroidPackages {
    toolsVersion = "26.1.1";
    platformToolsVersion = "35.0.2";
    buildToolsVersions = [ "35.0.0" ];
    platformVersions = [ "33" "34" "35" "36" ];
    includeEmulator = false;
    includeSystemImages = false;
  };
  androidSdk = androidComposition.androidsdk;
in
pkgs.mkShell {
  buildInputs = with pkgs; [
    flutter
    jdk17
    androidSdk
    patchelf
    cmake
    ninja
    llvm
  ];

  JAVA_HOME = "${pkgs.jdk17}";

  shellHook = ''
    # ── Android SDK ──
    SDK_SRC="${androidSdk}/libexec/android-sdk"
    SDK_DST="$HOME/.cache/android-sdk-nix"

    if [ ! -d "$SDK_DST/platforms" ]; then
      echo "正在复制 Android SDK..."
      rm -rf "$SDK_DST"
      cp -r "$SDK_SRC" "$SDK_DST"
      chmod -R u+w "$SDK_DST"
      rm -f "$SDK_DST"/.temp/*.zip 2>/dev/null
      mkdir -p "$SDK_DST/ndk/27.0.12077973"
      printf "Pkg.Desc = Android NDK\nPkg.Revision = 27.0.12077973\n" > "$SDK_DST/ndk/27.0.12077973/source.properties"
      NDK_BIN="$SDK_DST/ndk/27.0.12077973/toolchains/llvm/prebuilt/linux-x86_64/bin"
      mkdir -p "$NDK_BIN"
      ln -sf "$(which cmake)" "$NDK_BIN/cmake"
      ln -sf "$(which ninja)" "$NDK_BIN/ninja" 2>/dev/null || true
      for tool in clang clang++ ld.lld llvm-ar llvm-strip llvm-objcopy; do
        rm -f "$NDK_BIN/$tool"
        ln -sf "$(which "$tool" 2>/dev/null || echo "/usr/bin/$tool")" "$NDK_BIN/$tool"
      done
      echo "Android SDK 就绪"
    fi
    export ANDROID_HOME="$SDK_DST"
    export ANDROID_SDK_ROOT="$SDK_DST"

    # ── Flutter SDK（复制到可写位置以下载 arm64 引擎）──
    FLUTTER_SRC="${pkgs.flutter}"
    FLUTTER_DST="$HOME/.cache/flutter-nix"

    if [ ! -d "$FLUTTER_DST/bin" ]; then
      echo "正在复制 Flutter SDK..."
      cp -r "$FLUTTER_SRC" "$FLUTTER_DST"
      chmod -R u+w "$FLUTTER_DST"
    fi
    export FLUTTER_ROOT="$FLUTTER_DST"
    export PATH="$FLUTTER_DST/bin:$PATH"

    # 检查并下载 Android arm64 引擎（Nix 包默认不含真机架构）
    ENGINE_DIR="$FLUTTER_DST/bin/cache/artifacts/engine/android-arm64-release"
    if [ ! -d "$ENGINE_DIR" ]; then
      echo "正在下载 Android arm64 引擎文件..."
      flutter precache --android 2>&1 | tail -3
    fi

    # ── 修复 AAPT2 ──
    if command -v patchelf &>/dev/null; then
      NIX_LD=$(cat "$NIX_CC/nix-support/dynamic-linker" 2>/dev/null || echo "")
      if [ -n "$NIX_LD" ]; then
        find ~/.gradle/caches -name "aapt2" -type f -executable 2>/dev/null | while read f; do
          patchelf --set-interpreter "$NIX_LD" "$f" 2>/dev/null || true
        done
      fi
    fi

    echo "=== Flutter 开发环境已激活 ==="
    flutter --version
    echo "ANDROID_HOME=$ANDROID_HOME"
  '';
}
