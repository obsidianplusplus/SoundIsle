# 开源来源与第三方声明

声屿使用 Swift、SwiftUI、AVFoundation、MediaPlayer、Security 和系统网络框架实现原生客户端。音乐内容、账号、歌单及会员服务由 QQ 音乐提供。

## QQMusicApi

QQ 音乐协议适配参考 [L-1124/QQMusicApi](https://github.com/L-1124/QQMusicApi)。本项目包含该项目相关算法与请求格式的 Swift 移植，不依赖其 Python 运行时。

参考版本为 `0.9.0`，对应源码提交 `76c79f1438cc8d87b4d42d2bafcdef9fd8c50ec0`。主要来源：

| 组件 | 上游文件 |
| --- | --- |
| 请求执行与协议公参 | [executor.py](https://github.com/L-1124/QQMusicApi/blob/76c79f1438cc8d87b4d42d2bafcdef9fd8c50ec0/qqmusic_api/core/executor.py)、[versioning.py](https://github.com/L-1124/QQMusicApi/blob/76c79f1438cc8d87b4d42d2bafcdef9fd8c50ec0/qqmusic_api/core/versioning.py) |
| 协议会话 | [android_session.py](https://github.com/L-1124/QQMusicApi/blob/76c79f1438cc8d87b4d42d2bafcdef9fd8c50ec0/qqmusic_api/utils/android_session.py) |
| QIMEI 注册与加密 | [qimei.py](https://github.com/L-1124/QQMusicApi/blob/76c79f1438cc8d87b4d42d2bafcdef9fd8c50ec0/qqmusic_api/utils/qimei.py) |
| 手机号登录 | [login.py](https://github.com/L-1124/QQMusicApi/blob/76c79f1438cc8d87b4d42d2bafcdef9fd8c50ec0/qqmusic_api/modules/login.py) |
| 请求签名 | [sign.py](https://github.com/L-1124/QQMusicApi/blob/76c79f1438cc8d87b4d42d2bafcdef9fd8c50ec0/qqmusic_api/algorithms/sign.py) |
| QRC 自定义 Triple DES | [tripledes.py](https://github.com/L-1124/QQMusicApi/blob/76c79f1438cc8d87b4d42d2bafcdef9fd8c50ec0/qqmusic_api/algorithms/tripledes.py) |

QQMusicApi 项目采用 `GPL-3.0-or-later`。其中自定义 Triple DES 文件声明为 `GPL-3.0-only`，原作者版权声明为 `Copyright (c) 2024 沉默の金 <cmzj@cmzj.org>`。对应 Swift 文件保留上述归属和许可证标记。完整许可证见 [LICENSE-QQMusicApi.txt](../LICENSE-QQMusicApi.txt)。

## 协议文档

- [手机号登录](https://l-1124.github.io/QQMusicApi/tutorial/login/)
- [登录接口](https://l-1124.github.io/QQMusicApi/reference/modules/login/)
- [用户资料](https://l-1124.github.io/QQMusicApi/reference/modules/user/)
- [歌单](https://l-1124.github.io/QQMusicApi/reference/modules/songlist/)
- [歌曲与音源](https://l-1124.github.io/QQMusicApi/reference/modules/song/)
- [歌词](https://l-1124.github.io/QQMusicApi/reference/modules/lyric/)

这些资料来自第三方开源项目，不代表腾讯官方 SDK 或接入授权。上游服务变更可能影响客户端功能。

## 随附媒体

体验模式的三首器乐由项目脚本合成，源码位于 `Scripts/generate_demo_audio.py`。应用图标源文件位于 `App/Resources/Assets.xcassets`，图标生成脚本位于 `Scripts/GenerateAppIcon.swift`。

在线曲目、封面、歌词及账号资料由 QQ 音乐服务返回，相关内容的权利属于各自权利人。
