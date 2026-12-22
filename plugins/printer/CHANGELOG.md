# Changelog

## 1.0.0

- Added `Print Current File` and `Print Selection` commands for Windows.
- Added a plugin toolbar button and context-menu entries for file, tab, editor, and selection contexts.
- Opened the Windows system print dialog so the user chooses the printer; the command exits without a job when the dialog is cancelled.
- Inlined the PowerShell code in `args.windows` under `-Command`, with `command`, `args`, and `env` declared as platform objects containing only a Windows branch.
- Passed the current file path through `env.windows.PLUGIN_FILE` and read the selection from standard input.
- Printed through `System.Drawing.Printing.PrintDocument`, setting `DocumentName` to the source file name (`Winc Selection` for selections) and drawing text line by line in a `PrintPage` handler.
- Declared a `powershell` process permission without narrowing it to a script file, because the plugin bundles no `.ps1` file.
