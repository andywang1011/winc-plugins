# 系统打印

这个插件会打开 Windows 系统打印对话框，让用户自己选择打印机，然后把 Winc 当前打开的文件或编辑器中选中的文本送去打印。插件本身不是可执行程序，它只声明命令，并调用系统已有的 `powershell.exe` 执行内联在清单中的打印代码。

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
| 打印当前文件（选择打印机） | 命令面板、插件工具栏、文件/标签/编辑器右键菜单 | 先保存文件，再打开系统打印对话框 |
| 打印选区（选择打印机） | 命令面板、编辑器/选区右键菜单 | 打开系统打印对话框，然后把选中文本作为纯文本打印 |

用户在对话框中点「取消」时，插件直接结束，不提交任何打印任务。插件不再额外弹出 Winc 确认框，系统打印对话框本身就是确认环节。

「打印当前文件」需要从文件、标签或编辑器上下文触发；文件夹右键菜单不提供当前文件，所以插件已从该菜单移除。文件名通过环境变量 `PLUGIN_FILE` 传入，这个写法与 Winc 官方插件一致。

## 实现原理

Winc 的 v1 插件清单是纯声明式的。本插件按照 Winc 官方插件的写法组织清单：

- `command` 写成平台对象 `{"windows": "powershell"}`，`args` 与 `env` 也写成平台对象，只提供 Windows 分支，因为插件声明了 `platforms: ["windows"]`。
- PowerShell 代码内联在 `args.windows` 的 `-Command` 参数里，参数为 `-NoProfile -NonInteractive -Command`，不附带任何 `.ps1` 脚本文件。
- 当前文件路径只通过 `env.windows.PLUGIN_FILE` 传入，命令代码用 `$env:PLUGIN_FILE` 读取；选区文本由 Winc 通过标准输入传入，命令代码用 `[Console]::OpenStandardInput()` 读取。
- 命令代码先加载 Windows Forms 与 System.Drawing 程序集，用 `System.Windows.Forms.PrintDialog` 打开系统打印对话框，再从 `PrinterSettings.PrinterName` 读取用户选中的打印机。
- 打印不再依赖 `printto` 动词或 `Out-Printer`。命令代码创建 `System.Drawing.Printing.PrintDocument`，把它的 `DocumentName` 显式设为源文件名（选区命令设为 `Winc Selection`），用 `PrintPage` 事件逐行绘制文本内容，再调用 `Print()` 输出到用户所选打印机。

文档名来自 `PrintDocument.DocumentName`。微软文档说明该属性的默认值是 `document`，并且它决定打印队列与打印状态对话框里显示的文档名；本插件据此把源文件名写入该属性，从而让打印作业带有文件名。

Windows PowerShell 5.1 在 `-NonInteractive` 与默认模式下都使用单线程单元，实测结果均为 `STA`，因此不需要额外加 `-STA`。

## 已知限制

- 只支持 Windows。
- 开发环境的安全策略拦截了 .NET 程序集运行时加载，所以打印对话框的弹窗行为未做运行时实测；物理打印也未实测。
- 打印内容是纯文本，按行绘制，不保留富文本排版、图片和页眉页脚。
- 系统打印对话框里设置的份数、页码范围等页面选项，由 `PrintDocument` 的默认页设置决定，对话框中的改动不会全部反映到实际输出。
- 未保存的文档由 `save: file` 先保存；未命名文档无法走文件路径打印。
- Microsoft Print to PDF 的另存对话框默认文件名是否取自 `DocumentName`，本插件未做运行时实测。

## 参考

- Winc. "18. 插件." *Winc 操作手册*, winc.si/zh-cn/manual/plugins/. Accessed 22 Dec. 2026.
- DEEIX-AI. "winc.docker/plugin.json." *winc-plugins 仓库*, github.com/DEEIX-AI/winc-plugins/blob/main/plugins/winc.docker/plugin.json. Accessed 22 Dec. 2026.
- DEEIX-AI. "winc.github/plugin.json." *winc-plugins 仓库*, github.com/DEEIX-AI/winc-plugins/blob/main/plugins/winc.github/plugin.json. Accessed 22 Dec. 2026.
- Microsoft. "PrintDialog Class (System.Windows.Forms)." *Microsoft Learn*, learn.microsoft.com/en-us/dotnet/api/system.windows.forms.printdialog. Accessed 22 Dec. 2026.
- Microsoft. "PrinterSettings.PrinterName Property (System.Drawing.Printing)." *Microsoft Learn*, learn.microsoft.com/en-us/dotnet/api/system.drawing.printing.printersettings.printername. Accessed 22 Dec. 2026.
- Microsoft. "Managing Printers." *Microsoft Learn*, learn.microsoft.com/en-us/windows/win32/shell/print. Accessed 22 Dec. 2026.
