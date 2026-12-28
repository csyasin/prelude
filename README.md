# Prelude

Prelude 是一款原生 macOS 键盘启动器。通过简短的按键序列，你可以打开应用、访问文件夹或运行脚本。

## 安装

**系统要求**　Apple Silicon Mac，macOS 14 或更高版本。

[下载 Prelude.dmg](https://github.com/csyasin/prelude/releases/latest/download/Prelude.dmg)，打开后将 Prelude 拖入「应用程序」文件夹，然后启动。

## 快速开始

按下 `Control + Space` 唤起 Prelude，松开后按 `a` 进入「应用」分组，再按 `s` 打开 Safari。菜单会提示下一步可用的按键，熟悉后无需等菜单展开。

| 默认按键 | 操作 |
| --- | --- |
| `Control + Space` | 唤起 Prelude |
| `Backspace` | 返回上一级，在顶层退出导航 |
| `Esc` | 退出导航 |
| 按住 `Control` 再按指令键 | 执行后留在当前分组 |
| `Command + ,` | 在 Prelude 激活时打开偏好设置 |

点击菜单栏中的 Prelude 图标，选择「偏好设置 → 通用」，可以更改激活快捷键和连续执行修饰键，或在灵动岛与悬浮面板之间切换。

## 配置

在「偏好设置 → 按键序列」中添加分组、录入按键和编辑脚本，也可以直接编辑 `~/.config/prelude/preluderc`。保存后自动生效。

```text
a 应用
    s Safari : open -b com.apple.Safari
    t 终端 : open -b com.apple.Terminal

g 前往
    d 下载 : open "$HOME/Downloads"
```

- 用 `按键 名称` 定义分组，用 `按键 名称 : 命令` 定义指令。命令由 zsh 执行，每条占一行。
- 每级缩进 4 个空格或 1 个 Tab，全文统一使用一种。
- 同级按键不能重复。可用单个小写英文字母、数字或 ASCII 符号（`#` 除外）。空格键写作 `<space>`，注释以 `#` 开头并独占一行。

[查看完整默认配置](Sources/Prelude/Resources/preluderc)

## 本地开发

需要 Xcode 26 或更高版本。在仓库根目录运行以下命令。

```sh
swift test
./scripts/build.sh
open dist/Prelude.app
```

[第三方许可声明](THIRD_PARTY_NOTICES.md)
