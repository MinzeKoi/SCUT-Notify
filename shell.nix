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
  ];

  FLUTTER_ROOT = "${pkgs.flutter}";
  JAVA_HOME = "${pkgs.jdk17}";

  shellHook = ''
    # 将 SDK 复制到可写目录（首次慢，之后复用）
    SDK_SRC="${androidSdk}/libexec/android-sdk"
    SDK_DST="$HOME/.cache/android-sdk-nix"

    if [ ! -d "$SDK_DST/platforms" ]; then
      echo "正在复制 Android SDK 到可写目录..."
      rm -rf "$SDK_DST"
      cp -r "$SDK_SRC" "$SDK_DST"
      chmod -R u+w "$SDK_DST"

      # 删除损坏的 NDK zip 并创建占位目录
      rm -f "$SDK_DST"/.temp/*.zip 2>/dev/null
      mkdir -p "$SDK_DST/ndk/27.0.12077973"
      printf "Pkg.Desc = Android NDK\nPkg.Revision = 27.0.12077973\n" > "$SDK_DST/ndk/27.0.12077973/source.properties"

      # 创建假的 NDK toolchain/cmake 占位，链接到系统 cmake
      NDK_BIN="$SDK_DST/ndk/27.0.12077973/toolchains/llvm/prebuilt/linux-x86_64/bin"
      mkdir -p "$NDK_BIN"
      ln -sf "$(which cmake)" "$NDK_BIN/cmake"
      ln -sf "$(which ninja)" "$NDK_BIN/ninja" 2>/dev/null || true
      for tool in clang clang++ ld.lld llvm-ar llvm-strip; do
        touch "$NDK_BIN/$tool" && chmod +x "$NDK_BIN/$tool"
      done

      echo "完成"
    fi

    export ANDROID_HOME="$SDK_DST"
    export ANDROID_SDK_ROOT="$SDK_DST"

    # 每次进入都修复 Gradle 缓存中的 AAPT2（NixOS 兼容）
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
