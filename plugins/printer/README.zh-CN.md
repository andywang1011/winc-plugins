# 系统打印

这个插件会打开 Windows 系统打印对话框，让用户自己选择打印机，然后把 Winc 中打开的文件或编辑器中选中的文本送去打印。插件本身不是可执行程序，它只声明命令，并调用系统已有的 `powershell.exe` 执行内联在清单中的打印代码。

## 运行环境

- Windows 系统，且至少安装一台打印机。
- 系统 PATH 中能找到 `powershell`。
- Winc 0.3.978 或更高版本。

首次启用插件时，Winc 会要求批准 `powershell` 进程权限。本插件与 Winc 官方插件一样，只声明进程名，不再把权限限定到某个脚本文件，因为打印逻辑已经内联在命令参数里。

## 安装

在 Winc 中打开「设置 → 插件 → 添加插件 → 从 git 地址安装」，填入仓库地址 `https://github.com/andywang1011/winc-plugins.git`，然后启用「系统打印」插件并批准 `powershell` 权限。

## 命令

| 命令 | 位置 | 行为 |
| --- | --- | --- |
| 打印文件 | 命令面板、插件工具栏、文件/标签/编辑器右键菜单 | 先保存文件，再打开系统打印对话框 |
| 打印选区 | 命令面板、编辑器/选区右键菜单 | 打开系统打印对话框，然后把选中文本作为纯文本打印 |

用户在对话框中点「取消」时，插件直接结束，不提交任何打印任务。插件不再额外弹出 Winc 确认框，系统打印对话框本身就是确认环节。

「打印文件」需要从文件、标签或编辑器上下文触发；文件夹右键菜单不提供当前文件，所以插件已从该菜单移除。当前文件路径通过环境变量 `PLUGIN_FILE` 传入，这个写法与 Winc 官方插件一致。

## 实现原理

Winc 的 v1 插件清单是纯声明式的。本插件按照 Winc 官方插件的写法组织清单：

- `command` 写成平台对象 `{"windows": "powershell"}`，`args` 与 `env` 也写成平台对象，只提供 Windows 分支，因为插件声明了 `platforms: ["windows"]`。
- PowerShell 代码内联在 `args.windows` 的 `-Command` 参数里，参数为 `-NoProfile -NonInteractive -Command`，不附带任何 `.ps1` 脚本文件。
- 当前文件路径只通过 `env.windows.PLUGIN_FILE` 传入，命令代码用 `$env:PLUGIN_FILE` 读取；选区文本由 Winc 通过标准输入传入，命令代码用 `[Console]::OpenStandardInput()` 读取。
- 命令代码先加载 Windows Forms 与 System.Drawing 程序集，用 `System.Windows.Forms.PrintDialog` 打开系统打印对话框，再从 `PrinterSettings.PrinterName` 读取用户选中的打印机。
- 命令代码创建 `System.Drawing.Printing.PrintDocument`，用 `Graphics.MeasureString` 测量文本并把超出可打印宽度的行拆成多段，在 `PrintPage` 事件中逐段跨页绘制，再调用 `Print()` 输出到用户所选打印机。

Windows PowerShell 5.1 在 `-NonInteractive` 与默认模式下都使用单线程单元，实测结果均为 `STA`，因此不需要额外加 `-STA`。

## 实测结果

2026 年 12 月 23 日，作者在 Winc 中对 `plugin.json` 执行「打印文件」，并在系统打印对话框中选择 PDF24。对话框正常弹出并接受打印机选择；PDF24 Creator（GPL Ghostscript 10.08.0）生成了一份 3 页 A4 PDF（595 × 842 pt）。

这份 PDF 的内容流共含 188 个文本绘制块，最长的一个块为 51 个字符。嵌入的 Consolas 9 pt 子集字体单字符宽度为 550/1000 em，51 个字符约占 252 pt，加上 72 pt 左边距后右边缘位于 324 pt，小于 595 pt 的页宽，因此长行已自动换行，不会在页面边缘被截断。

2026 年 12 月 23 日，作者也在 Winc 的编辑模式右键菜单&快捷键方式中实测了「打印选区」，功能正常。

## 已知限制

- 只支持 Windows。
- 打印内容是纯文本，按行绘制，不保留富文本排版、图片和页眉页脚。(特别注意markdown文档是以代码方式打印)
- 系统打印对话框里设置的份数、页码范围等页面选项，由 `PrintDocument` 的默认页设置决定，对话框中的改动不会全部反映到实际输出。
- 未保存的文档由 `save: file` 先保存；未命名文档无法走文件路径打印。

## 参考

- Winc. "18. 插件." *Winc 操作手册*, winc.si/zh-cn/manual/plugins/. Accessed 22 Dec. 2026.
- DEEIX-AI. "winc.docker/plugin.json." *winc-plugins 仓库*, github.com/DEEIX-AI/winc-plugins/blob/main/plugins/winc.docker/plugin.json. Accessed 22 Dec. 2026.
- DEEIX-AI. "winc.github/plugin.json." *winc-plugins 仓库*, github.com/DEEIX-AI/winc-plugins/blob/main/plugins/winc.github/plugin.json. Accessed 22 Dec. 2026.
- Microsoft. "PrintDialog Class (System.Windows.Forms)." *Microsoft Learn*, learn.microsoft.com/en-us/dotnet/api/system.windows.forms.printdialog. Accessed 22 Dec. 2026.
- Microsoft. "PrinterSettings.PrinterName Property (System.Drawing.Printing)." *Microsoft Learn*, learn.microsoft.com/en-us/dotnet/api/system.drawing.printing.printersettings.printername. Accessed 22 Dec. 2026.
- Microsoft. "Managing Printers." *Microsoft Learn*, learn.microsoft.com/en-us/windows/win32/shell/print. Accessed 22 Dec. 2026.
