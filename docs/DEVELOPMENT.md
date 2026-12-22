# 开发、构建与验证

[返回首页](../README.md) · [隐私说明](PRIVACY.md) · [贡献指南](../CONTRIBUTING.md)

所有命令在仓库根目录执行。主工程不需要其他项目目录。生成物和测试报告写入被忽略的 `.build/`，地图依赖放在 `Vendor/`。

## 1. 开发环境

使用 macOS、完整 Xcode 16.4、可用的 iPhone 模拟器和 Python 3.9+。工程使用 Swift 5 语言模式，最低部署版本为 iOS 16.0，界面面向竖屏 iPhone。下列测试命令以 Apple Silicon 为例。

```bash
xcodebuild -version
xcrun simctl list runtimes
xcrun simctl list devices available
python3 --version
./Tools/bootstrap.sh
```

如找不到 `xcodebuild`，请在 Xcode 的 Settings → Locations 中选择完整的 Command Line Tools，并在 Components 中安装 iOS 模拟器运行时。初始化脚本只用标准库和 macOS 自带命令。运行应用不依赖 Python。

`bootstrap.sh` 下载动态框架，校验后解压到临时目录，再放入 `Vendor/MapLibre.xcframework`。断网时可传入本地官方 ZIP。脚本拒绝替换内容不同的现有副本。上游版本、许可与校验值见[依赖说明](../THIRD_PARTY.md)。

## 2. 编译和启动

普通调试直接打开 `iFruit.xcodeproj`，选择 `iFruit` Scheme、iPhone 模拟器和 Run。仅检查编译时执行以下命令。

```bash
xcodebuild -project iFruit.xcodeproj -scheme iFruit -configuration Debug \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath .build/Debug CODE_SIGNING_ALLOWED=NO build
```

运行 UI 测试前请新建一台**专用模拟器**。以下示例对应 iOS 18.6。其他版本请用 `xcrun simctl list runtimes` 中实际安装的标识替换。后续步骤在同一终端执行，以保留 `DEVICE`。

```bash
DEVICE=$(xcrun simctl create iFruit-Test \
  com.apple.CoreSimulator.SimDeviceType.iPhone-15-Pro \
  com.apple.CoreSimulator.SimRuntime.iOS-18-6)
xcrun simctl boot "$DEVICE"
xcrun simctl bootstatus "$DEVICE" -b
```

## 3. 测试层次

| 命令 | 作用 |
| --- | --- |
| `./Tools/check-trips.sh` | 在 Mac 上编译实际订单模型。两种服务 × 三种保留选项 × 五种结算结果，共 30 项。用合成坐标检查编码和反序列化后的收据，整个测试无需联网。 |
| `./Tools/test.sh "$DEVICE" Core01 Simulator` | 从干净安装运行 13 组核心 UI 场景，检查桌面、通知、聊天与联系人、相机、跨应用图片传递、购房扣款、扫描、订单、系统模式和偏好持久化。 |
| `./Tools/test.sh "$DEVICE" Tour01 Simulator testZVisualTour` | 从干净安装单独进入 14 个应用，检查入口可点并导出屏幕截图。 |
| `./Tools/test.sh "$DEVICE" Home01 Simulator testAHome` | 指定单个方法。第四个参数之后还可追加更多方法名。 |

第二个参数是本轮唯一名称，第三个是可复用的编译目录名。脚本禁用测试并行。结果包括 `.build/Core01.xcresult`、`.build/Core01-summary.json`、`.build/Core01.log` 和 `.build/Core01-shots/`。查看[测试源码](../Tests/HandsetTests.swift)可了解断言与顺序。

部分测试会消费未读提醒、生成照片或买入房产。独立运行上表各组之前请使用新的专用模拟器，或只在刚创建的专用模拟器上移除测试安装。这个操作会清除该应用的数据。

```bash
xcrun simctl uninstall "$DEVICE" app.ifruit.handset
```

结束测试时仅回收本轮创建的设备。

```bash
xcrun simctl shutdown "$DEVICE"
xcrun simctl delete "$DEVICE"
```

开源初版已在 Xcode 16.4、iPhone 15 Pro 模拟器和 iOS 18.6 上分批通过 13 组核心测试、14 个应用入口巡检和 30 项收据隐私检查。arm64 Release 编译、包内资源解码与临时副本试签通过。

核心测试使用模拟取景和离线地图。还需在实际目标设备上验证相机、权限拒绝、定位、签名安装以及计划支持的 iOS 版本。不要把第三方在线服务可用性当作本地测试前提。

## 4. 真机与打包

在 Xcode 里为主程序选择自己的签名团队并提供唯一 Bundle ID。正常编辑开发不需要运行打包脚本。若需检查未签名的 arm64 产物，在保留仓库默认标识和版本号的干净副本中执行以下命令。

```bash
./Tools/package.sh
```

脚本在 `.build/iFruit.ipa` 生成未签名的 Release 包。它检查主程序和内嵌 MapLibre 真机架构、系统版本、模型、权限、资源、隐私清单及 ZIP 文件结构。上游 6.25.0 真机切片的 plist 可能标为模拟器，[verify.py](../Tools/verify.py) 会在核对 Mach-O 平台后仅修正打包暂存副本，原依赖不变。临时解包副本会进行媒体解码和本地试签检查。

未签名包无法直接安装。实际安装须使用与应用标识、设备匹配的签名和描述文件，并签署嵌入框架。变更版本、标识、模型或示例数量后需同步审查 [打包断言](../Tools/verify.py)。不要向仓库提交私钥、证书、签名配置或产物。

## 5. 模块导览

| 目录 | 关键对象与用途 |
| --- | --- |
| [Phone](../Phone/) | `FruitPhone` 创建 `Handset`。`Shell` 组装各入口，`Surface` 在桌面、锁屏、提醒、最近与应用间切换。`Handset.tick()` 在应用处于前台时更新订单和通知。 |
| [WhatUp](../Modules/WhatUp/) | `MessageScreen` 提供会话。联系人列表由单聊摘要生成，使用虚构 ID 在聊天与电话之间跳转。 |
| [RydeMe](../Modules/RydeMe/) | `RideScreen` 包装叫车流程。`Account` 负责订单和结算，`StreetPlanner` 协调可选地图服务。 |
| [ScooterBros](../Modules/ScooterBros/) | `GarageScreen` 提供车辆管理和服务订单。主壳根据完成状态发出应用内提醒。 |
| [YuanJiao](../Modules/YuanJiao/) | `BankScreen` 展示虚拟账本。房产页通过银行模块提交购买，产权和账单随同一份数据保存。 |
| [Snapmatic](../Modules/Snapmatic/) | `SocialScreen` 加载内置动态和本地互动。相册可以传递图片到发帖编辑器。 |
| [Pulse](../Modules/Pulse/) | `ScannerScreen` 调用 Vision 和 Core ML。模型的 `labels` 元数据必须与 `Media/Targets.txt` 的 ID 和顺序完全对应。 |
| [Artwork](../Artwork/) · [Media](../Media/) | 自绘壁纸、头像、Asset Catalog、演示内容、铃声、许可、隐私清单与 Core ML 包。运行时不会下载模型。 |

六个模块各自编译成 `IF` 前缀的静态库，共用主程序资源。新增工具时先在 [Handset.swift](../Phone/Handset.swift) 定义 `AppID`、本地化名称和布局，再在 [Shell.swift](../Phone/Shell.swift) 接入界面和跳转，最后补上稳定的无障碍标识与测试。主程序使用同步文件夹，在已有目录添加文件通常无需编辑工程文件。

## 6. 可选维护操作

编译主应用无需下列 Python 包。检查图片需 Pillow，部分美术与声音脚本另需 NumPy。建议在本地虚拟环境内安装。

```bash
python3 -m venv .venv
source .venv/bin/activate
python3 -m pip install Pillow==11.3.0 numpy==2.0.2
python3 Tools/audit.py
```

- `python3 Tools/preview.py deliver Tour01` 从上文的视觉巡检生成两张预览图，输出到 `.build/`。检查隐私后再选择性导入文档。
- `python3 Tools/record.py "$DEVICE" Simulator Demo01` 在仍运行的全新模拟器上录制专用演示测试，需要带 `libx264` 的 FFmpeg。录像和日志留在 `.build/`。
- `python3 Tools/project.py` 会覆盖工程描述和共享 Scheme。变更依赖或 Target 前先保存现有修改，运行后检查差异。
- `python3 Tools/art.py`、`python3 Tools/avatars.py`、`python3 Tools/chimes.py` 分别重绘部分美术、插画头像和铃声，运行时会改动对应文件。维护应用图标时请同时检查 Asset Catalog 中的图标副本。

## 常见问题

| 现象 | 处理 |
| --- | --- |
| `No such module MapLibre` | 从仓库根目录运行初始化脚本，确认存在 `Vendor/MapLibre.xcframework`，重新打开 Xcode。 |
| 下载中断或 SHA-256 不符 | 用官方发布页中的动态 ZIP 重试。不要跳过校验，代理返回的错误页也可能被保存成 ZIP。 |
| iOS 运行时或设备不可用 | 检查 `xcrun simctl list devices available`。脚本固定 arm64 模拟器，其他架构需自行调整目标并验证。 |
| 扫描器找不到模型 | 恢复完整 `Street.mlpackage` 及匹配的标签表，执行 `python3 Tools/audit.py` 检查摘要，重新构建。 |
| 首次启动没有预期的通知或订单 | 查看是否复用了已有沙盒。使用新测试机和唯一运行名重试，避免误删个人设备数据。 |
| 照片、地图不可用 | 使用模拟样片或离线路网。真机权限需在 iOS 设置中单独核查，外部服务可能限流或不可达。 |
