# Winc Plugins

本仓库存放 Winc 声明式插件，按 Winc Registry 的插件规范采用 `plugins/<插件目录>/` 布局。每个插件目录自带清单、说明、许可证、语言文件与图标。

## 插件列表

| 插件 ID | 目录 | 说明 |
| --- | --- | --- |
| `local.print` | `plugins/printer/` | 打开 Windows 系统打印对话框，让用户选择打印机后打印当前文件或选区 |

## 安装

在 Winc 中打开「设置 → 插件 → 添加插件 → 从 git 地址安装」，填入仓库地址 `https://github.com/andywang1011/winc-plugins.git`，然后启用所需插件并批准其权限。

各插件的功能、运行环境与已知限制见对应目录内的 README。
