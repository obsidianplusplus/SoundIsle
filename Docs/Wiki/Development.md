# 开发与工程结构

## 工具与构建

项目使用 Swift 与 SwiftUI，面向 visionOS 27.0 或更高版本。使用 Xcode 27.2 或更新版本打开 `SoundIsle.xcodeproj`，选择 `SoundIsle` scheme。

构建模拟器应用：

```sh
xcodebuild -project SoundIsle.xcodeproj -scheme SoundIsle \
  -configuration Debug \
  -destination 'generic/platform=visionOS Simulator' \
  -derivedDataPath build
```

主应用和小组件扩展使用同一开发团队签名。项目级构建设置 `SOUNDISLE_APP_GROUP` 对应两个目标共用的 App Group，安装步骤见[快速开始](Getting-Started.md)。不要将个人证书、描述文件、账号凭证或设备标识提交到仓库。

## 主要模块

| 路径 | 职责 |
| --- | --- |
| `App/SoundIsleApp.swift` | 窗口、环境、播放栏与弹窗 |
| `App/Core/AppStore.swift` | 账号、音乐库、搜索与播放操作 |
| `App/Core/PlayerController.swift` | AVPlayer、队列、音源线路和系统媒体控制 |
| `App/Core/QQMusicClient.swift` | 腾讯服务请求、协议会话与数据转换 |
| `App/Core/QQDeviceIdentity.swift` | 本机生成的协议设备档案与 QIMEI 初始化 |
| `App/Core/QQRequestSigner.swift` | 请求签名与歌词解密 |
| `App/Core/PlaybackBookmark.swift` | 本机保存的曲目、队列与进度 |
| `Widgets/`、`Shared/` | 空间小组件与共享的曲目显示信息 |
| `App/Core/CredentialVault.swift` | 系统钥匙串中的凭证读写 |
| `App/Views/` | 发现、音乐库、账号与播放器界面 |
| `App/Resources/` | 图标与随附音频 |
| `Scripts/` | 图标与体验音频生成脚本 |

## 请求与数据流

界面通过 `AppStore` 发起操作。`QQMusicClient` 负责原生 HTTPS 请求与返回数据转换，登录凭证通过 `CredentialVault` 保存。播放请求取得候选音源后交给 `PlayerController`，歌词与播放进度由界面同步呈现。

账号切换、退出登录与新请求会更新请求状态，过期返回不会覆盖新的账号或曲目。歌单写操作按当前账号权限执行。

媒体地址仅接受支持的安全线路。客户端保留音源的原始授权参数，不忽略系统证书错误，也不通过修改证书校验来适配无效地址。

## 参与维护

提交功能或修复时，说明用户遇到的问题、修改后的行为和相关使用场景。功能说明应反映当前实现；尚未支持的能力应明确标注。

协议适配涉及上游代码时，保留版权、许可证与来源链接。相关资料见[开源来源与第三方声明](../Sources.md)。
