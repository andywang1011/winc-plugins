# System Print

This plugin opens the Windows print dialog so the user can choose a printer, then prints the file open in Winc or the text selected in the editor. The plugin contains no executable runtime; it only declares commands and starts the system-installed `powershell.exe` to run code inlined in the manifest.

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
| Print Current File (Choose Printer) | Command palette, plugin toolbar, file/tab/editor context menus | Saves the file, then opens the system print dialog |
| Print Selection (Choose Printer) | Command palette, editor/selection context menus | Opens the system print dialog, then prints the selected text as plain text |

When the user cancels the dialog, the plugin exits without submitting a job. The plugin no longer shows a separate Winc confirmation, because the system print dialog serves as the confirmation step.

Print Current File must be triggered from a file, tab, or editor context. The folder context menu does not provide a current file, so the plugin has been removed from that menu. The file path reaches the command through the `PLUGIN_FILE` environment variable, matching the pattern used by the official Winc plugins.

## How it works

Winc v1 plugins are purely declarative. This plugin follows the layout used by the official Winc plugins:

- `command` is a platform object `{"windows": "powershell"}`, and `args` and `env` are platform objects with only a Windows branch, because the plugin declares `platforms: ["windows"]`.
- The PowerShell code is inlined in the `-Command` argument under `args.windows`, with the arguments `-NoProfile -NonInteractive -Command`; no `.ps1` script file is bundled.
- The current file path is passed only through `env.windows.PLUGIN_FILE` and read as `$env:PLUGIN_FILE`. The selected text is passed by Winc through standard input and read with `[Console]::OpenStandardInput()`.
- The command loads the Windows Forms and System.Drawing assemblies, opens `System.Windows.Forms.PrintDialog`, and reads the chosen printer from `PrinterSettings.PrinterName`.
- Printing no longer relies on the `printto` verb or `Out-Printer`. The command creates a `System.Drawing.Printing.PrintDocument`, sets its `DocumentName` explicitly to the source file name (`Winc Selection` for the selection command), draws the text line by line in a `PrintPage` handler, and calls `Print()` on the chosen printer.

Microsoft documents that `PrintDocument.DocumentName` defaults to `document` and determines the document name shown in the print queue and print status dialog. This plugin writes the source file name into that property so the print job carries a file name.

Windows PowerShell 5.1 uses a single-threaded apartment both with `-NonInteractive` and in its default mode; both were measured as `STA`, so no extra `-STA` flag is needed.

## Known limitations

- Windows only.
- The development environment's security policy blocks runtime loading of .NET assemblies, so the print dialog was not verified at runtime; physical printing was not tested either.
- Output is plain text drawn line by line; rich formatting, images, headers, and footers are not preserved.
- Copies, page ranges, and other page options chosen in the print dialog are governed by the `PrintDocument` default page settings; not every dialog change is reflected in the output.
- `save: file` saves the current document first; an unnamed document cannot be printed by file path.
- Whether the Microsoft Print to PDF save dialog takes its default name from `DocumentName` was not verified at runtime.

## References

- Winc. "18. 插件." *Winc 操作手册*, winc.si/zh-cn/manual/plugins/. Accessed 22 Dec. 2026.
- DEEIX-AI. "winc.docker/plugin.json." *winc-plugins repository*, github.com/DEEIX-AI/winc-plugins/blob/main/plugins/winc.docker/plugin.json. Accessed 22 Dec. 2026.
- DEEIX-AI. "winc.github/plugin.json." *winc-plugins repository*, github.com/DEEIX-AI/winc-plugins/blob/main/plugins/winc.github/plugin.json. Accessed 22 Dec. 2026.
- Microsoft. "PrintDialog Class (System.Windows.Forms)." *Microsoft Learn*, learn.microsoft.com/en-us/dotnet/api/system.windows.forms.printdialog. Accessed 22 Dec. 2026.
- Microsoft. "PrinterSettings.PrinterName Property (System.Drawing.Printing)." *Microsoft Learn*, learn.microsoft.com/en-us/dotnet/api/system.drawing.printing.printersettings.printername. Accessed 22 Dec. 2026.
- Microsoft. "Managing Printers." *Microsoft Learn*, learn.microsoft.com/en-us/windows/win32/shell/print. Accessed 22 Dec. 2026.
