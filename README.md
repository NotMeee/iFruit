# iFruit · SwiftUI 手机模拟器

在一个 iPhone 应用里体验另一部手机。收到未接来电后可以回拨、转到聊天，叫车后可以回桌面等提醒，拍好的照片可以发到本机动态、识别或设为壁纸。14 个入口共享同一个桌面和提醒中心。

**iOS 16+ · SwiftUI · Core ML · MapLibre · 中文 / English**

[快速运行](#快速运行) · [14 款应用截图](docs/images/apps.jpg) · [开发与测试](docs/DEVELOPMENT.md) · [数据与隐私](docs/PRIVACY.md) · [第三方许可](THIRD_PARTY.md) · [English](docs/EN.md)

![iPhone 15 Pro 模拟器上的桌面、提醒中心和锁屏](docs/images/handset.jpg)

这是一个非官方的独立界面实验。桌面、锁屏、通话、聊天、交易、新闻、天气、健康数值和订单均在应用内模拟。不会替换 iOS、拨打电话或产生真实订单和扣款。模拟锁屏没有密码，不能保护数据。

## 快速运行

使用安装完整 Xcode 和 iOS 模拟器的 Mac。已验证的环境为 Apple Silicon、Xcode 16.4、iOS 18.5 SDK 和 iOS 18.6 模拟器。工程采用 Xcode 16 的同步文件夹，Swift 5 语言模式。准备好 Git 和 Python 3.9 或更新版本。

```bash
git clone https://github.com/NotMeee/iFruit.git
cd iFruit
./Tools/bootstrap.sh
open iFruit.xcodeproj
```

1. 第一次运行脚本会从 GitHub 下载约 10 MB 的 MapLibre Native 6.25.0，核验 SHA-256 后放入 `Vendor/`。模型和样例数据已包含在仓库中。只用模拟器时无需证书、API 密钥、Git LFS 或 CocoaPods。
2. 在 Xcode 选择 **iFruit** Scheme 和一台 iPhone 模拟器，按 **⌘R**。首次编译会处理约 77 MB 的 Core ML 权重，请等到桌面出现。
3. 打开桌面提醒，点「未接来电」再点「发消息」，即可体验一次跨应用跳转。**默认使用离线地图**，无需开放定位、相机和照片权限即可体验示例。

若下载受限，可从 [MapLibre 官方发布页](https://github.com/maplibre/maplibre-native/releases/tag/ios-v6.25.0) 获取 `MapLibre.dynamic.xcframework.zip`，执行 `./Tools/bootstrap.sh "$HOME/Downloads/MapLibre.dynamic.xcframework.zip"`。不要解压或改用静态框架。

真机调试请在 Xcode 的 **Signing & Capabilities** 选自己的 Team 和唯一 Bundle ID。若已有同标识的版本且希望保留数据，请使用不同标识。签名配置留在本地。命令行编译、未签名打包和排错见[开发指南](docs/DEVELOPMENT.md)。

## 操作速览

- **桌面**　轻点打开，长按查看名称。下滑看提醒，上滑看最近使用，右下角锁定。锁屏上滑返回。
- **底栏**　从左到右为最近使用、桌面、提醒。打开编辑器或全屏照片时，先关闭当前弹窗。
- **提醒**　点条目跳转，叉号标记单条已读，勾号批量标记。聊天记录仍会保留。最近使用最多保留八项，重启后重新建立。
- **个性化**　在设置里选择 10、13 或 14 个图标、18 张内置壁纸、10 种铃声、自定义照片、机主资料和中英文界面。AI 爽窥保留中文。

| 入口 | 推荐体验 |
| --- | --- |
| 聊么 · 联系人 | 阅读群聊、模拟回复、拨号和收藏联系人。从单聊打开联系人，再返回聊天。 |
| 飞车兄弟 · 坐我行 | 安排维修或送车，选择车型、上下车，离开模块后从完成提醒返回。 |
| 相机 · 相册 | 在模拟取景中试用 17 种滤镜，拍摄、收藏和设置壁纸。真机可选择启用摄像头。 |
| Snapmatic · AI 爽窥 | 把相册照片发到本地动态或用端侧模型识别车辆与地标。内置示例对应预设标签，真实输入可能误判。 |
| 元交 · 罪城地产 | 在虚构账户中查看收支，购买房产后核对产权、扣款与账单。叫车和车库各用自己的模拟余额。 |
| 健身 · 天气 | 完成训练，查看模拟体力。切换温度单位时桌面和锁屏同步更新。 |
| 新闻 · 设置 | 收藏本机新闻，切换语言、头像和布局。调度和车库开关为内置演示。 |

<details>
<summary>展开查看 14 个应用、壁纸与最近使用</summary>

![开源版实际运行画面，来自全新安装的模拟器](docs/images/apps.jpg)

</details>

## 数据、开发与许可

仓库使用虚构对话、插画头像和演示账户。聊天、图片和交易会在本机持久化。启用在线地图会向所选服务发送地图或路线相关请求，行程结算后默认隐藏在线地点名。详情见[数据流、权限及清理方式](docs/PRIVACY.md)。

从 [Shell.swift](Phone/Shell.swift) 查看 14 个入口如何组装，从 [Handset.swift](Phone/Handset.swift) 了解通知与界面切换。欢迎阅读[贡献指南](CONTRIBUTING.md)和[安全反馈说明](SECURITY.md)。

本项目的原创代码按 [MIT](LICENSE) 开源。地图、模型、照片、视频及相关标识的权利分别归原权利人所有，参见[来源和使用条件](THIRD_PARTY.md)。项目与 Rockstar Games、Take-Two Interactive 和 Apple 无隶属、授权或背书关系。
