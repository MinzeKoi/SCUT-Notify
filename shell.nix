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
    steam-run
    patchelf
  ];

  FLUTTER_ROOT = "${pkgs.flutter}";
  JAVA_HOME = "${pkgs.jdk17}";

  shellHook = ''
    # 将 SDK 复制到可写目录（首次慢，之后复用）
    SDK_SRC="${androidSdk}/libexec/android-sdk"
    SDK_DST="/tmp/android-sdk-$(whoami)"

    if [ ! -d "$SDK_DST/platforms" ]; then
      echo "正在复制 Android SDK 到可写目录..."
      rm -rf "$SDK_DST"
      cp -r "$SDK_SRC" "$SDK_DST"
      chmod -R u+w "$SDK_DST"

      # 删除损坏的 NDK zip 并创建占位目录，骗过 Gradle 的 NDK 安装
      rm -f "$SDK_DST"/.temp/*.zip 2>/dev/null
      mkdir -p "$SDK_DST/ndk/27.0.12077973"
      printf "Pkg.Desc = Android NDK\nPkg.Revision = 27.0.12077973\n" > "$SDK_DST/ndk/27.0.12077973/source.properties"

      echo "完成"
    fi

    # 修复 Gradle 缓存中 AAPT2 的链接器（NixOS 兼容）
    if command -v patchelf &>/dev/null; then
      NIX_LD=$(cat "$NIX_CC/nix-support/dynamic-linker" 2>/dev/null || echo "")
      if [ -n "$NIX_LD" ]; then
        find ~/.gradle/caches -name "aapt2" -type f -executable 2>/dev/null | while read f; do
          patchelf --set-interpreter "$NIX_LD" "$f" 2>/dev/null || true
        done
      fi
    fi

    export ANDROID_HOME="$SDK_DST"
    export ANDROID_SDK_ROOT="$SDK_DST"

    echo "=== Flutter 开发环境已激活 ==="
    flutter --version
    echo "ANDROID_HOME=$ANDROID_HOME"
  '';
}
