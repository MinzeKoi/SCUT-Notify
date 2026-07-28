# SCUT-Notify

华南理工大学新闻通知爬取 + 手机通知推送 Flutter 应用。

## 功能

- 从本科生院 API 拉取最新通知公告（标题、链接）
- 新通知检测，系统通知栏推送
- 点击通知跳转浏览器打开原文
- App 内浏览新闻列表，支持手动刷新和已读标记
- 多来源扩展预留

## 技术栈

| 技术 | 用途 |
|------|------|
| Flutter 3.44.8 | 跨平台 UI 框架 |
| sqflite | 本地 SQLite 数据库 |
| Riverpod | 状态管理 |
| flutter_local_notifications | 系统通知栏推送 |
| url_launcher | 跳转系统浏览器 |
| http | HTTP 请求 |

## 快速开始

```bash
# 进入开发环境
nix-shell

# 构建并安装
cd scut_notify
flutter pub get
flutter build apk --split-per-abi
adb install build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

详细构建指南见 [scut_notify/README.md](scut_notify/README.md)。

## 项目结构

```
├── shell.nix                 # NixOS 开发环境
├── AGENTS.md                 # AI 编程指南
├── scut_notify/              # Flutter 应用
│   ├── lib/                  # Dart 源码
│   ├── android/              # Android 平台配置
│   ├── test/                 # 单元测试
│   └── README.md             # 构建与部署指南
└── docs/superpowers/         # 设计文档 + 实现计划
```
