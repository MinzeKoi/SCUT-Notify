# SCUT-Notify 构建与部署指南

## 前置条件

1. NixOS 系统（已提供 `shell.nix`）
2. 安卓手机开启 USB 调试模式
3. 手机已连接电脑

## 一、首次构建

```bash
# 1. 进入开发环境（首次运行需下载约 1.6 GB 依赖，请耐心等待）
nix-shell

# 2. 生成 Android 平台文件（在 shell.nix 环境中）
cd scut_notify
flutter create --org com.scutnotify --platforms=android .

# 3. 修改 AndroidManifest.xml 添加权限
# 编辑 android/app/src/main/AndroidManifest.xml，在 <manifest> 内添加：
#   <uses-permission android:name="android.permission.INTERNET"/>
#   <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
#   <uses-permission android:name="android.permission.VIBRATE"/>

# 4. 安装依赖
flutter pub get

# 5. 静态分析
flutter analyze

# 6. 运行测试
flutter test

# 7. 构建调试 APK
flutter build apk --debug

# APK 位于: build/app/outputs/flutter-apk/app-debug.apk
```

## 二、安装到手机

```bash
# 通过 adb 安装（需安装 android-tools）
adb install build/app/outputs/flutter-apk/app-debug.apk

# 或直接将 APK 传到手机手动安装
```

## 三、手机端配置（重要）

1. **首次打开**：App 会请求通知权限，请允许
2. **防止杀后台**：
   - 进入手机「设置」→「应用设置」→「SCUT-Notify」
   - 关闭「电池优化」限制
   - 开启「自启动」权限（HyperOS 有此选项）
3. **首次使用**：点击 App 内刷新按钮，手动拉取一次数据

## 四、API 格式调整

API `https://jw.scut.edu.cn/zhinan/jw/api/v2/getIndexAdvertisement.do` 的实际返回格式可能与 `FetchService._parseResponse()` 中的预期不完全一致。如果发现：
- 新闻列表为空
- 标题显示异常
- 链接不对

请用浏览器打开该 API 地址，查看实际 JSON 结构，然后修改 `lib/services/fetch_service.dart` 中的 `_parseResponse()`、`_extractId()`、`_extractLink()` 方法。

## 五、开发迭代

```bash
# 进入环境
nix-shell
cd scut_notify

# 修改代码后
flutter analyze    # 检查错误
flutter test        # 运行测试
flutter run         # 热重载调试（需要手机连接）
flutter build apk --debug  # 重新构建
```

## 文件结构

```
scut_notify/
├── lib/
│   ├── main.dart                      # 应用入口 + WorkManager
│   ├── models/news_item.dart          # 数据模型
│   ├── services/
│   │   ├── fetch_service.dart         # API 爬虫
│   │   ├── database_service.dart      # SQLite 数据库
│   │   └── notification_service.dart  # 通知推送
│   ├── providers/news_provider.dart   # Riverpod 状态管理
│   ├── screens/
│   │   ├── home_screen.dart           # 新闻列表主页
│   │   └── settings_screen.dart       # 设置页
│   └── widgets/news_list_item.dart    # 列表项组件
└── test/
    ├── database_service_test.dart
    ├── fetch_service_test.dart
    └── news_provider_test.dart
```
