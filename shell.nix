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
    jdk17
    androidSdk
    patchelf
    cmake
    ninja
    llvm
    curl
    xz
    git
    gh
    which
  ];

  JAVA_HOME = "${pkgs.jdk17}";

  # 传递版本号给 shellHook
  FLUTTER_VER = "3.44.8";

  shellHook = ''
    # ── 代理配置 ──
    export http_proxy="http://127.0.0.1:7890"
    export https_proxy="http://127.0.0.1:7890"
    export HTTP_PROXY="http://127.0.0.1:7890"
    export HTTPS_PROXY="http://127.0.0.1:7890"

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

    # ── 官方 Flutter SDK（Nix 包缺少 Android libflutter.so）──
    FLUTTER_VER="3.44.8"
    FLUTTER_DST="$HOME/.cache/flutter-official"

    if [ ! -f "$FLUTTER_DST/bin/internal/shared.sh" ]; then
      echo "正在下载官方 Flutter SDK $FLUTTER_VER..."
      rm -rf "$FLUTTER_DST"
      FLUTTER_URL="https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_$FLUTTER_VER-stable.tar.xz"
      # 大文件下载绕过代理（代理会导致 SSL 中断）
      (unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY; curl -L --retry 10 --retry-delay 15 --max-time 3600 "$FLUTTER_URL" -o /tmp/flutter.tar.xz) || {
        echo "下载失败，请检查网络后重试"
        rm -f /tmp/flutter.tar.xz
        exit 1
      }
      mkdir -p "$FLUTTER_DST"
      tar xf /tmp/flutter.tar.xz -C "$FLUTTER_DST" --strip-components=1
      rm /tmp/flutter.tar.xz
      echo "Flutter SDK 就绪"
    fi
    export FLUTTER_ROOT="$FLUTTER_DST"
    export PATH="$FLUTTER_DST/bin:$PATH"

    # 首次使用官方 SDK 时修复 FHS 二进制文件
    NIX_LD=$(cat "$NIX_CC/nix-support/dynamic-linker" 2>/dev/null || echo "")
    if [ -n "$NIX_LD" ] && [ ! -f "$FLUTTER_DST/.patchelf-done" ]; then
      echo "正在修复 Flutter SDK 二进制文件的动态链接器..."
      find "$FLUTTER_DST/bin/cache" -type f -executable 2>/dev/null | while read f; do
        file "$f" 2>/dev/null | grep -q "ELF" && patchelf --set-interpreter "$NIX_LD" "$f" 2>/dev/null || true
      done
      touch "$FLUTTER_DST/.patchelf-done"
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
