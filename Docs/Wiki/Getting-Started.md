# 快速开始

## 环境要求

| 项目 | 要求 |
| --- | --- |
| 设备 | Apple Vision Pro，或 Xcode 中的 visionOS 模拟器 |
| 系统 | visionOS 27.0 或更高版本 |
| 开发工具 | Xcode 27.2 或更高版本，包含 visionOS SDK |
| 在线音乐 | 网络连接、QQ 音乐账号及相应曲目权限 |

## 从源码安装

1. 下载项目源码并解压，或将仓库克隆到本机。
2. 使用 Xcode 打开 `SoundIsle.xcodeproj`。
3. 选择 `SoundIsle` scheme。
4. 选择 visionOS 模拟器，或已配对的 Apple Vision Pro。
5. 如需安装到真机，为 SoundIsle 和 SoundIsleWidgets 选择同一开发团队。扩展的 Bundle Identifier 以主应用的标识加点号开头。两个目标都需启用 App Groups，使用同一个已注册的组，并将项目构建设置 SOUNDISLE_APP_GROUP 设为该组标识。
6. 点击 **Run**。

模拟器使用项目自带的模拟器签名配置。安装到真机需要安装者自己的开发者签名；不同团队签名的应用不能作为通用真机安装包使用。

也可以在项目目录使用命令行构建模拟器应用：

```sh
xcodebuild -project SoundIsle.xcodeproj -scheme SoundIsle \
  -configuration Debug \
  -destination 'generic/platform=visionOS Simulator' \
  -derivedDataPath build
```

## 首次打开

未登录时，应用进入体验模式。你可以试听随附器乐、查看歌词、切换播放模式，并体验本机喜欢与歌单操作。这些内容与 QQ 音乐账号数据分别保存。

若要使用自己的音乐库，点击“登录 QQ 音乐”，按[账号与音乐库](Account.md)中的步骤完成登录。

## 界面导览

- **发现**：浏览推荐歌单与歌曲。
- **搜索**：搜索单曲，并继续加载更多结果。
- **我的歌单**：查看创建、收藏的歌单与喜欢的音乐。
- **我的**：查看账号资料、最近播放及设置。
- **底部播放栏**：控制当前曲目，展开歌词与播放队列。
