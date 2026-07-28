# SCUT-Notify 构建与部署指南

## 前置条件

1. NixOS 系统（已提供 `shell.nix`）
2. 安卓手机开启 USB 调试模式
3. 手机已连接电脑

## 一、首次构建

```bash
# 1. 进入开发环境（首次需下载 Flutter SDK 约 1.4 GB + Android SDK 依赖，请耐心等待）
nix-shell

# 2. 生成 Android 平台文件
cd scut_notify
flutter create --org com.scutnotify --platforms=android .

# 3. 安装依赖
flutter pub get

# 4. 静态分析 + 测试
flutter analyze
flutter test

# 5. 构建 release APK（分架构）
flutter build apk --split-per-abi
```

APK 位置：
- `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`（真机）
- `build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk`
- `build/app/outputs/flutter-apk/app-x86_64-release.apk`（模拟器）

## 二、安装到手机

```bash
adb install build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

## 三、手机端配置

1. **首次打开**：App 会请求通知权限，请允许
2. **HyperOS 注意**：如遇杀后台导致通知延迟，进入「设置」→「应用」→「SCUT-Notify」，关闭电池优化

## 四、开发迭代

```bash
nix-shell
cd scut_notify

flutter analyze    # 检查代码
flutter test        # 运行测试
flutter build apk --split-per-abi  # 构建
```

## 五、常见问题

### AAPT2 无法运行

```bash
NIX_LD=$(cat $NIX_CC/nix-support/dynamic-linker)
find ~/.gradle/caches -name "aapt2" -type f -exec patchelf --set-interpreter "$NIX_LD" {} \;
flutter build apk --split-per-abi
```

### 拉取数据为空

用浏览器打开 API 地址查看实际 JSON 格式，然后调整 `lib/services/fetch_service.dart` 中的解析逻辑。

## 文件结构

```
lib/
├── main.dart                      # 应用入口
├── models/news_item.dart          # 数据模型
├── services/
│   ├── fetch_service.dart         # API 爬虫 + JSON 解析
│   ├── database_service.dart      # SQLite 数据库（单例）
│   └── notification_service.dart  # 通知推送 + 权限请求
├── providers/news_provider.dart   # Riverpod 状态管理
├── screens/
│   ├── home_screen.dart           # 新闻列表主页
│   └── settings_screen.dart       # 设置页
└── widgets/news_list_item.dart    # 列表项组件
```
