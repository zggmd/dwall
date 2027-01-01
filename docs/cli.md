# dwall 命令行接口

[首页](../README.md) · [使用指南](usage.md) · [编译](build.md)

脚本和其他程序通过本地可执行文件调用 dwall。命令区分大小写。无需启动 HTTP 服务。内部 Unix socket、配置文件结构及以下划线开头的命令仅用于程序内部通信，不作为稳定的外部接口。

## 命令

| 命令 | 行为 |
| --- | --- |
| `dwall help`、`dwall -h`、`dwall --help` | 输出帮助。无参数时效果相同。 |
| `dwall displays` | 每行一个显示器，依次列出编号、名称、逻辑尺寸和缩放倍率。 |
| `dwall set FILE...\|DIRECTORY [--order sequential\|random] [--display N\|all] [--fit MODE]` | 设置本地素材。动态媒体会自动启动或复用播放进程，解除手动暂停。 |
| `dwall status` | 查看屏幕、素材、播放状态和电源策略。无后台实例时输出 `Stopped`。 |
| `dwall pause` / `dwall resume` | 暂停全部动态屏幕或解除手动暂停。自动暂停条件仍然生效。 |
| `dwall stop` | 退出播放进程，保留配置。重复调用成功。 |
| `dwall power balanced\|eco\|performance` | 保存全局节能策略，即使当前没有播放进程也能设置。 |
| `dwall autostart on\|off` | 写入或移除当前用户的登录项，下次登录生效。 |
| `dwall keepalive on\|off\|status` | 从 v0.3.0 起支持。切换或查看[异常退出恢复](usage.md#进程保活)，默认关闭。输出中的 `registered` 表示当前会话已注册任务，用 `dwall status` 确认实际播放状态。 |
| `dwall optimize FILE [--resolution HEIGHTp] [--fps N]` | 将视频或多帧图片转成静音 HEVC MOV，成功后仅向标准输出写入缓存文件路径。 |
| `dwall cache info` / `dwall cache clear` | 查看缓存目录、文件数和字节数。清理时保留配置仍引用的文件。 |

## 参数与副作用

| 参数 | 默认值 | 有效值和约束 |
| --- | --- | --- |
| `FILE` | 与目录二选一 | 可读本地普通文件，支持相对路径和绝对路径。含空格时整体引用。 |
| `DIRECTORY` | 可选 | 可传入一个目录代替文件列表，非递归读取，按文件名自然排序。 |
| `--order` | `sequential` | 多文件按输入顺序循环，`random` 每轮洗牌。单文件显式指定此选项也会启用轮播的静态图片保护。 |
| `--display` | `1` | 正整数对应本次 `displays` 输出。`all` 会替换全部单屏设置。 |
| `--fit` | `cover` | `cover` 等比铺满并裁剪，`contain` 等比完整显示，`stretch` 拉伸。 |
| `--resolution` | `1080p` | 16p–2160p 的整数高度上限，宽度上限 4096。不会放大，宽高向下取偶数且至少 16。 |
| `--fps` | `30` | 整数 1–60。限制输出帧率，不为低帧率素材插帧。 |

多文件或目录用法见[轮播示例](usage.md#顺序和随机轮播)。选项在所有路径之后以独立的键和值传递，不要重复同一选项。仅单文件且未指定 `--order` 时，单帧图片会直接设置系统桌面，命令完成后没有其他动态壁纸时，后台实例退出。登录自启如已启用，会在下次登录恢复已有动态设置。要关闭此行为需运行 `dwall autostart off`。

## 输出与错误

正常完成返回 0。参数错误、文件不可读、指定屏幕不存在、转码失败等已处理的错误返回 1，并向标准错误写入 `dwall:` 开头的消息。后台未运行时，`pause` 和 `resume` 返回错误，`status` 和 `stop` 仍成功。

`set` 成功表示已处理设置。播放器随后仍可能因遮挡而暂停，或遇到媒体错误。以下为示意输出，字段顺序和文本可能随版本调整。

```text
PID 1234 | Power balanced | AC
[1] Main Display | Playing | cover
/path/to/ocean.mp4
1920x1080 hvc1 30.0fps hardware-capable=true rate=1.0 time=2.80s
```

`Paused (occluded)` 表示系统报告窗口完全不可见。`Released` 表示已释放播放器，条件恢复后会重新载入。`hardware-capable` 仅说明设备支持该编码的硬件解码。状态可能包含绝对路径和屏幕名称，公开反馈前请脱敏。

## 脚本调用

将文件名作为单独的参数传入，先检查转换结果，再设置壁纸。除 `optimize` 的路径外，文本输出主要面向人阅读。

```sh
#!/bin/sh
set -eu
file="$1"
movie="$(dwall optimize "$file" --resolution 1080p --fps 24)"
dwall set "$movie" --display 1 --fit cover
dwall status
```

自 v0.3.0 起，`DWALL_HOME` 可在测试时改写配置、缓存和登录项文件的根目录，同时隔离控制 socket 和保活任务。请使用较短的专用目录，避免超过 Unix socket 的路径长度限制。屏幕和 macOS 静态壁纸仍然共享。v0.2.0 不隔离控制 socket，不能用旧版进行并行测试。
