# 许可与素材来源

[MIT](LICENSE) 适用于本项目原创源代码和脚本。下列依赖、素材和第三方标识仍适用各自的许可或权利。分发修改版时请保留适用的作者署名、许可和免责声明。应用内可从「设置 → 关于」查看文本。

## 地图

- [MapLibre Native for iOS 6.25.0](https://github.com/maplibre/maplibre-native/releases/tag/ios-v6.25.0) 使用 [BSD 2-Clause](Media/MapLibre-License.txt)。Copyright © MapLibre contributors、MapTiler.com、Mapbox。构建脚本按[官方 Swift 包清单](https://github.com/maplibre/maplibre-native-distribution/blob/6.25.0/Package.swift)下载动态框架，保留其隐私清单。官方归档 SHA-256 为 `d758f92d7a9001080b9a596960684cb60b84e0fb2b6cde6f8c5cdb59ca87c1ad`。
- 城市地图使用 [OpenFreeMap](https://openfreemap.org/)、[© OpenMapTiles](https://openmaptiles.org/) 和 [© OpenStreetMap contributors · ODbL](https://www.openstreetmap.org/copyright)。应用保留地图署名入口及服务说明。仓库没有打包在线图块数据库。
- 地点查询由 [Photon / komoot](https://photon.komoot.io/) 提供。路线查询使用 [OSRM / FOSSGIS](https://routing.openstreetmap.de/) 和 [Project OSRM](https://project-osrm.org/)。[Apple MapKit](https://developer.apple.com/maps/) 为可选系统服务。公开实例有独立使用政策和容量限制，大规模分发前请评估配额、托管方式和用户告知。

## 端侧视觉模型

模型基于 Wu 等人的 [TinyCLIP，ICCV 2023](https://github.com/microsoft/Cream/tree/main/TinyCLIP)，规格为 ViT-39M/16 Text-19M、YFCC-15M。项目使用图像编码器和预先计算的文本向量，转换为 Core ML 格式。详见[原作者许可](https://github.com/microsoft/Cream/blob/main/TinyCLIP/LICENSE)及[随包保留的 Microsoft MIT 文本](Media/Credits.txt)。[上游模型集合](https://huggingface.co/collections/wkcn/tinyclip-model-zoo-6581aa105311fe07be88cb0d)提供原始权重信息。

以下是仓库所含转换结果的 SHA-256，不代表上游训练文件的校验值。仓库提供可编译的模型和推理代码，未包含训练集、完整训练环境或原始训练快照。

| 文件 | SHA-256 |
| --- | --- |
| `Media/Street.mlpackage/Data/com.apple.CoreML/model.mlmodel` | `c1724c66027af4fbffc611f561dbf04e573225944c16b07a3f8e7aaa3413550f` |
| `Media/Street.mlpackage/Data/com.apple.CoreML/weights/weight.bin` | `6954493a748e91d86bfce55a276f7a1212c9ca012aa0e3a4085fbcef76b359e2` |
| `Media/Targets.txt` | `c5daf92b93af5e8a7a4a79d4d9511b251822a8293d24d31ab7c54e5896295fe1` |

## 照片、视频与图形

| 用途 | 来源和对应关系 |
| --- | --- |
| 聊天配图、图库和部分壁纸 | [12 张 Unsplash 图片](Media/DemoCredits.txt) |
| 房源 | [5 张 Unsplash 配图](Media/HomeCredits.txt) |
| 动态与短片 | [每项作品、作者与原链接](Media/sm_credits.txt)。18 张 Unsplash 照片，3 段 Pexels 短片及相应封面。 |
| 扫描示例 | [Pexels 跑车、街道与天际线照片及处理说明](Media/Credits.txt) |
| 桌面和联系人 | [图标与抽象壁纸](Tools/art.py)、[插画头像](Tools/avatars.py)、[铃声](Tools/chimes.py)可在本地生成。系统符号通过 Apple API 按平台提供。 |

摄影和视频经裁切、调色、合成或剪辑，用于应用内演示和运行截图。请遵循 [Unsplash License](https://unsplash.com/license) 与 [Pexels License](https://www.pexels.com/license/)，不要将素材拆出作为图库包转售或再分发。照片中出现的人物、场所、品牌与虚构剧情无关。图库许可不会自动授予肖像、商标或其他第三方权利。

## 参考与归属

交互研究参考公开的[手机桌面与应用说明](https://allthings.how/gta-6-phone-apps/)和[联系人与通话说明](https://allthings.how/gta-6-how-to-use-phone-call-contacts/)。文档截图来自本仓库编译的应用。名称、商标与品牌标识由各自权利人持有。项目独立开发，无官方隶属或背书。发布衍生作品前请独立核对素材授权，并按需替换名称、图标和示例内容。
