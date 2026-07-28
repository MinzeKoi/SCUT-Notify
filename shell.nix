{ pkgs ? import <nixpkgs> { } }:
pkgs.mkShell {
  buildInputs = with pkgs; [
    flutter
    jdk17
  ];

  FLUTTER_ROOT = "${pkgs.flutter}";

  shellHook = ''
    echo "=== Flutter 开发环境已激活 ==="
    flutter --version
  '';
}
