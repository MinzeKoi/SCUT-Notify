{ pkgs ? import <nixpkgs> { } }:
let
  androidComposition = pkgs.androidenv.composeAndroidPackages {
    toolsVersion = "26.1.1";
    platformToolsVersion = "34.0.4";
    buildToolsVersions = [ "34.0.0" ];
    platformVersions = [ "34" ];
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

  ANDROID_HOME = "${androidSdk}/libexec/android-sdk";
  ANDROID_SDK_ROOT = "${androidSdk}/libexec/android-sdk";
  FLUTTER_ROOT = "${pkgs.flutter}";
  JAVA_HOME = "${pkgs.jdk17}";

  shellHook = ''
    echo "=== Flutter 开发环境已激活 ==="
    flutter --version
    echo "ANDROID_HOME=$ANDROID_HOME"
  '';
}
