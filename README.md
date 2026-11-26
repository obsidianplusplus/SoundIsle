# 声屿 SoundIsle

为 Apple Vision Pro 打造的原生 QQ 音乐第三方客户端。

在空间中浏览音乐、管理歌单、查看同步歌词。声屿采用 SwiftUI 界面与系统媒体控制，直接连接 QQ 音乐服务，无需部署额外服务器。

[下载源码](https://github.com/obsidianplusplus/SoundIsle/releases) · [快速开始](https://github.com/obsidianplusplus/SoundIsle/wiki/Getting-Started) · [使用手册](https://github.com/obsidianplusplus/SoundIsle/wiki) · [常见问题](https://github.com/obsidianplusplus/SoundIsle/wiki/FAQ)

![声屿发现页面](Docs/Screenshots/Discover.png)

## 功能

- **发现与搜索**：推荐歌单、推荐歌曲、单曲搜索和分页浏览。
- **你的音乐库**：创建的歌单、收藏的歌单、我喜欢和本机最近播放。
- **歌单管理**：创建与删除自己的歌单，添加与移除歌曲，喜欢与取消喜欢。
- **音乐播放**：播放队列、上一首与下一首、进度控制、音量、随机播放和循环模式。
- **音质选择**：流畅、标准、高品质、无损、臻品音质和臻品母带，按曲目与账号返回可用档位。
- **同步歌词**：当前行放大与高亮、平滑换行、翻译、点击跳转和手动浏览。
- **个性外观**：八种主题颜色，账号头像与本机外观偏好保存。
- **系统集成**：后台音频、跨应用混音和远程播放控制。
- **手机号登录**：短信验证码登录、腾讯官方安全验证页面和本机登录状态保存。
- **离线体验**：无需登录即可试听随附的三首原创器乐，浏览界面并体验本机歌单。

![声屿播放器](Docs/Screenshots/Player.png)

## 安装与运行

需要 **visionOS 27.0 或更高版本**。从源码构建需要 **Xcode 27.2 或更高版本**以及 visionOS SDK。版本变化见[更新日志](CHANGELOG.md)。

1. 下载源码，使用 Xcode 打开 `SoundIsle.xcodeproj`。
2. 选择 `SoundIsle` scheme。
3. 选择 visionOS 模拟器，或已连接的 Apple Vision Pro。
4. 真机运行时，在 **Signing & Capabilities** 中选择自己的开发团队，并设置可用的 Bundle Identifier。
5. 点击 **Run**。

模拟器使用工程内的模拟器签名配置。真机应用需要使用安装者自己的开发者签名。

详细步骤见[快速开始](Docs/Wiki/Getting-Started.md)。

## 使用

首次打开后可以直接进入体验模式。点击侧栏的“登录 QQ 音乐”，输入国家或地区代码与手机号，获取并填写短信验证码。若出现腾讯安全验证页面，完成页面操作后返回应用，再次获取验证码。

登录后，“我的歌单”显示账号中的歌单；发现和搜索中的歌曲可加入队列或直接播放。底部播放栏提供常用控制，展开后可以查看歌词与完整队列。

在线音质支持 AAC、MP3 与 FLAC 音源。菜单显示当前实际音源，未获得的档位不可选；偏好档位暂不可用时按可用音源回退并提示。歌曲可用性、会员权益、版权地区和设备限制由 QQ 音乐服务决定。声屿不包含音乐下载或会员权益绕过功能。

## 播放与场景

声屿允许音乐与其他应用音频混音。实际能否与某个沉浸应用同时发声，还取决于对方应用的音频设置及系统状态。来电、关闭音乐窗口等系统行为可能暂停音乐；中断后可以按播放恢复。详见[播放与空间场景](Docs/Wiki/Playback.md)。

## 隐私

登录与音乐请求由设备直接发送到腾讯服务。登录凭证保存在本机系统钥匙串中；最近播放与体验模式歌单保存在本机。声屿没有开发者代管的账号服务器。完整说明见[隐私与本机数据](Docs/Wiki/Privacy.md)。

## 文档

在线手册见 [Wiki](https://github.com/obsidianplusplus/SoundIsle/wiki)，以下文档也随源码提供。

- [快速开始](Docs/Wiki/Getting-Started.md)
- [账号与音乐库](Docs/Wiki/Account.md)
- [播放与空间场景](Docs/Wiki/Playback.md)
- [常见问题](Docs/Wiki/FAQ.md)
- [隐私与本机数据](Docs/Wiki/Privacy.md)
- [开发与工程结构](Docs/Wiki/Development.md)
- [开源来源与第三方声明](Docs/Sources.md)

## 开源与归属

声屿是独立开发的第三方客户端，与腾讯及 QQ 音乐没有官方隶属关系。QQ 音乐相关名称与商标属于其各自权利人。

项目以 GNU GPL v3 发布。原生协议实现参考 [L-1124/QQMusicApi](https://github.com/L-1124/QQMusicApi)，相关移植文件保留原作者版权及 SPDX 许可证声明。许可证见 [LICENSE](LICENSE)、[LICENSE-QQMusicApi.txt](LICENSE-QQMusicApi.txt) 和[第三方来源说明](Docs/Sources.md)。
