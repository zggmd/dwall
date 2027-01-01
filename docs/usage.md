# 使用指南

[首页](../README.md) · [编译安装](build.md) · [CLI 接口](cli.md) · [Codex 技能](skill.md)

## 设置与控制

在已登录的 macOS 图形会话中，按[快速开始](../README.md#快速开始)下载程序。若直接在解压目录运行，请将示例中的 `dwall` 改成 `./dwall`。将示例中的路径换成自己的本地文件。

```sh
dwall displays
dwall set "$HOME/Movies/Sea Breeze.mp4"
dwall set ~/Movies/ocean.mp4 --display 1 --fit cover
dwall set ~/Pictures/mist.webp --display 2 --fit contain
dwall set ~/Movies/ocean.mov --display all
dwall pause
dwall resume
dwall power eco
dwall status
dwall stop
```

- `set` 默认选择主屏（1），已有的其他屏幕设置保留。屏幕编号按当前系统顺序排列，保存时使用显示器 UUID。`all` 会清除各屏幕的单独设置，随后也适用于新连接的显示器。可再为某块屏幕指定其他文件。
- `cover` 等比例裁剪铺满，`contain` 完整显示并以黑色填充空白，`stretch` 拉伸。视频静音，自动循环。每个屏幕独立解码。
- 动态素材在桌面图标下方播放，关掉终端后继续运行。`pause` 保留当前画面，`stop` 退出后台进程，露出原系统桌面，保留上次设置。
- **单帧图片会直接更改 macOS 的系统壁纸**，退出时不会撤销。仅用于确实要更换静态壁纸的场景。首次使用新动图格式前应确认系统能识别多帧。
- `dwall autostart on` 或 `off` 控制下次登录恢复，默认不开启。请先把可执行文件放在固定位置。启用后，即使本次运行过 `stop`，下次登录也会尝试恢复。配置与素材需要保持可访问。
- 不修改锁屏、航拍壁纸资源或屏保。AppKit 不保证所有系统版本、台前调度、桌面小组件和第三方桌面工具组合下的层级完全一致。

## 顺序和随机轮播

```sh
dwall set ~/Movies/sea.mp4 ~/Movies/sky.mov ~/Pictures/rain.gif
dwall set "$HOME/Movies/壁纸" --order sequential --display 2
dwall set "$HOME/Movies/壁纸" --order random --display all --fit cover
```

多个文件默认按参数顺序播放。传入一个目录时，按文件名自然排序（2 在 10 之前），只读取当前层可见的 MP4、MOV、M4V、GIF、APNG、PNG 和 WebP 文件。设置和登录恢复时读取目录，增删文件后可重新运行 `set` 刷新。

每段视频播完、每张动图播放一轮后自动切换。默认 `sequential` 播到末尾后回到第一项。`random` 每轮打乱一次，素材各播放一次，多个不同文件时避免跨轮连续重复。轮播会跳过单帧图片及打开失败的素材。若没有可播放的动态素材，设置失败并保留原壁纸。

`--display all` 的屏幕共用播放列表，首先播完的屏幕触发整组切换。被遮挡的屏幕仍会暂停，恢复可见时显示当前条目。分别执行 `--display 1` 和 `--display 2` 可使用独立的播放列表。运行 `dwall status` 可查看当前路径、模式和序号。登录恢复会重新开始播放列表。

## 支持的媒体

视频优先使用本地 MP4、MOV、M4V 中的 H.264 或 HEVC 视频轨。实际兼容性由系统 AVFoundation 判断。没有附带 FFmpeg。状态中的 `hardware-capable` 表示硬件支持这种编码，无法证明特定文件的解码路径。

GIF、APNG（包括 .png 扩展名）和动态 WebP 通过 ImageIO 读取帧和延时。应用只保留当前帧和一个待显示帧，系统内部仍可能分配合成缓存。透明内容下方为黑色。单文件模式下动图始终循环，最短显示间隔约为 1/60 秒。

## 素材优化

```sh
dwall set "$(dwall optimize ~/Pictures/animation.gif)"
dwall set "$(dwall optimize ~/Movies/large.mp4 --resolution 1080p --fps 24)"
dwall cache info
dwall cache clear
```

`optimize` 显式生成静音 HEVC MOV 并输出路径，不覆盖原件。默认限制高度 1080、帧率 30，不放大小素材。支持 16p 至 2160p、1 到 60 fps。编码有损，适合 SDR 素材，透明区域合成到黑底。需保留原始色彩和帧间隔时直接使用源文件。

缓存按源路径、文件大小、修改时间和转换参数复用。完成转换时按最早生成顺序控制在 1 GiB 以内，转换中的临时文件需要额外空间。清理时保留当前配置引用的文件，包括停止播放后仍用于下次登录的文件。

## 节能

| 模式 | 电池供电 | 系统低电量模式 |
| --- | --- | --- |
| balanced（默认） | 播放 | 暂停 |
| eco | 暂停 | 暂停 |
| performance | 播放 | 播放 |

三种模式下，系统报告屏幕休眠、会话非活动、热状态严重或窗口完全不可见时都会暂停。不可见、休眠或会话非活动持续 30 秒会释放播放器，恢复时从头开始。手动暂停保留最后一帧。锁屏的额外通知取决于 macOS 版本。最大化窗口留出菜单栏或透明区域时，系统可能仍判定桌面可见。

## 进程保活

从 v0.3.0 起支持保活。请先将[下载的程序](../README.md#快速开始)安装在固定路径，再启用保活。

```sh
dwall keepalive on
dwall keepalive status
dwall keepalive off
```

- 默认关闭。切换开关时，正在运行的播放器会按已保存的配置重新启动，轮播从头开始，随机列表重新洗牌。未运行时只保存开关，等下次设置动态壁纸再生效。
- 开启后，当前图形会话中的 `launchd` 直接管理播放进程，无需额外的常驻监控程序。异常退出后会重新读取配置和本地素材，保留手动暂停和节能策略。系统限制频繁重启，短时间内再次退出可能需要等十秒左右。若配置损坏或没有可恢复的素材，程序会退出，修复后请重新 `set`。
- `dwall stop` 会停止播放并取消待执行的重启，保留保活偏好。下次 `set` 动态素材时重新启用保护。要永久关闭保活，使用 `dwall keepalive off`。登录自启单独由 `dwall autostart on|off` 控制。
- 保活只处理进程退出。进程仍在但处于暂停或卡住状态时，不会强制重启。播放本地素材无需网络。

## 文件与排查

- 设置位于 `~/Library/Application Support/dwall/config.json`。
- 保活任务配置位于 `~/Library/Application Support/dwall/renderer.plist`，通过 `keepalive off` 移除。
- 缓存位于 `~/Library/Caches/dwall`，自启配置位于 `~/Library/LaunchAgents/local.dwall.login.plist`。
- 控制通道使用用户临时目录中的 Unix socket。运行一个常驻播放进程，命令返回后控制端退出。

运行 `dwall status` 检查每块屏幕的当前状态。

| 现象 | 处理 |
| --- | --- |
| `Stopped` | 当前没有播放进程。重新运行 `set`，或确认上次设置的是单帧系统图片。 |
| `Paused (occluded)` | 让桌面露出一部分，等系统重新报告窗口可见。 |
| `Paused (manual)` | 运行 `dwall resume`。 |
| `Paused (battery)` | 接入电源，或按需改用 `balanced`。 |
| `Paused (low power mode)` | 退出系统低电量模式后会自动恢复。也可用 `dwall power performance` 持续允许低电量时播放，可能增加电池消耗。用 `dwall power balanced` 恢复默认策略。 |
| `Released` | 已因长时间不可见而释放播放器。检查源文件仍可访问，恢复可见后会重新加载。 |
| `Unknown display` | 运行 `dwall displays`，按当前编号设置。 |
| 无法解码 | 检查本地路径和视频轨道。可尝试提供使用 H.264 或 HEVC 编码的 MP4。 |

[性能数据和复测方法](../benchmarks/README.md)
