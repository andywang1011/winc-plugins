# System Print

This plugin opens the Windows print dialog so the user can choose a printer, then prints a file open in Winc or the text selected in the editor. The plugin contains no executable runtime; it only declares commands and starts the system-installed `powershell.exe` to run code inlined in the manifest.

## Requirements

- Windows with at least one printer installed.
- `powershell` available on PATH.
- Winc 0.3.978 or newer.

On first enable, Winc asks for `powershell` process permission. Like the official Winc plugins, the declaration names only the process; it no longer narrows the permission to a script file, because the print logic is inlined in the command arguments.

## Installation

In Winc, open Settings → Plugins → Add Plugin → Install from Git URL, enter the repository URL `https://github.com/andywang1011/winc-plugins.git`, then enable the System Print plugin and approve the `powershell` permission.

## Commands

| Command | Location | Behavior |
| --- | --- | --- |
| Print File | Command palette, plugin toolbar, file/tab/editor context menus | Saves the file, then opens the system print dialog |
| Print Selection | Command palette, editor/selection context menus | Opens the system print dialog, then prints the selected text as plain text |

When the user cancels the dialog, the plugin exits without submitting a job. The plugin no longer shows a separate Winc confirmation, because the system print dialog serves as the confirmation step.

Print File must be triggered from a file, tab, or editor context. The folder context menu does not provide a current file, so the plugin has been removed from that menu. The file path reaches the command through the `PLUGIN_FILE` environment variable, matching the pattern used by the official Winc plugins.

## How it works

Winc v1 plugins are purely declarative. This plugin follows the layout used by the official Winc plugins:

- `command` is a platform object `{"windows": "powershell"}`, and `args` and `env` are platform objects with only a Windows branch, because the plugin declares `platforms: ["windows"]`.
- The PowerShell code is inlined in the `-Command` argument under `args.windows`, with the arguments `-NoProfile -NonInteractive -Command`; no `.ps1` script file is bundled.
- The current file path is passed only through `env.windows.PLUGIN_FILE` and read as `$env:PLUGIN_FILE`. The selected text is passed by Winc through standard input and read with `[Console]::OpenStandardInput()`.
- The command loads the Windows Forms and System.Drawing assemblies, opens `System.Windows.Forms.PrintDialog`, and reads the chosen printer from `PrinterSettings.PrinterName`.
- Printing no longer relies on the `printto` verb or `Out-Printer`. The command creates a `System.Drawing.Printing.PrintDocument`, measures each line with `Graphics.MeasureString` and splits lines that exceed the printable width into segments, draws those segments in a `PrintPage` handler across pages, and calls `Print()` on the chosen printer.

Windows PowerShell 5.1 uses a single-threaded apartment both with `-NonInteractive` and in its default mode; both were measured as `STA`, so no extra `-STA` flag is needed.

## Verification

On 23 Dec. 2026, the author ran Print File inside Winc on the `plugin.json` file and selected PDF24 in the system print dialog. The dialog opened and accepted the printer selection. PDF24 Creator (GPL Ghostscript 10.08.0) produced a three-page A4 PDF (595 × 842 pt).

The PDF content streams contain 188 text-drawing blocks, and the longest block holds 51 characters. The embedded Consolas 9 pt subset has a 550/1000 em character width, so 51 characters occupy about 252 pt; with the 72 pt left margin, the right edge stays at 324 pt, well inside the 595 pt page width. Long lines are wrapped instead of being clipped at the page edge.

Print Selection was also exercised from the editor context menu and keyboard shortcut in Winc on 23 Dec. 2026, and the author reported that it worked without issues. No PDF output from that command was inspected for this README, so no layout measurements are claimed for it.

## Known limitations

- Windows only.
- Output is plain text drawn line by line; rich formatting, images, headers, and footers are not preserved.
- Copies, page ranges, and other page options chosen in the print dialog are governed by the `PrintDocument` default page settings; not every dialog change is reflected in the output.
- `save: file` saves the current document first; an unnamed document cannot be printed by file path.

## References

- Winc. "18. 插件." *Winc 操作手册*, winc.si/zh-cn/manual/plugins/. Accessed 22 Dec. 2026.
- DEEIX-AI. "winc.docker/plugin.json." *winc-plugins repository*, github.com/DEEIX-AI/winc-plugins/blob/main/plugins/winc.docker/plugin.json. Accessed 22 Dec. 2026.
- DEEIX-AI. "winc.github/plugin.json." *winc-plugins repository*, github.com/DEEIX-AI/winc-plugins/blob/main/plugins/winc.github/plugin.json. Accessed 22 Dec. 2026.
- Microsoft. "PrintDialog Class (System.Windows.Forms)." *Microsoft Learn*, learn.microsoft.com/en-us/dotnet/api/system.windows.forms.printdialog. Accessed 22 Dec. 2026.
- Microsoft. "PrinterSettings.PrinterName Property (System.Drawing.Printing)." *Microsoft Learn*, learn.microsoft.com/en-us/dotnet/api/system.drawing.printing.printersettings.printername. Accessed 22 Dec. 2026.
- Microsoft. "Managing Printers." *Microsoft Learn*, learn.microsoft.com/en-us/windows/win32/shell/print. Accessed 22 Dec. 2026.
