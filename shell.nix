{ pkgs ? import <nixpkgs> { } }:
let
  androidComposition = pkgs.androidenv.composeAndroidPackages {
    toolsVersion = "26.1.1";
    platformToolsVersion = "35.0.2";
    buildToolsVersions = [ "35.0.0" ];
    platformVersions = [ "35" ];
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
      echo "完成"
    fi

    export ANDROID_HOME="$SDK_DST"
    export ANDROID_SDK_ROOT="$SDK_DST"

    echo "=== Flutter 开发环境已激活 ==="
    flutter --version
    echo "ANDROID_HOME=$ANDROID_HOME"
  '';
}
