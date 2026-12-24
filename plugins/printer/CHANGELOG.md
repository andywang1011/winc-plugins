# Changelog

## 1.0.1

- Added an Interface Language plugin setting (`language`: Follow System, Simplified Chinese, or English; default Follow System) and passed it to both commands as `-Language ${setting:language}`.
- Localized the preview window title, labels, buttons, dialog and error messages, console errors, selection job name, and the WPF `DocumentViewer` built-in toolbar; Follow System resolves from the Windows display language.
- Detected the encoding of text files before reading: BOM (UTF-8, UTF-16 LE/BE, UTF-32 LE/BE), then strict UTF-8, then GB18030 (covering GBK/GB2312), then the system ANSI code page; GBK files now print correctly instead of showing garbled text.
- Treated files with a UTF-8/UTF-16/UTF-32 BOM or a BOM-less UTF-16 NUL pattern as text before the binary NUL check, so UTF-16 text files are no longer rejected as binary.
- Updated the Chinese and English READMEs with the encoding detection rules, limitations, and test results.

## 1.0.0

- Added two Windows commands, Print File and Print Selection, both opening the same WPF print preview window in preview mode.
- Added a plugin toolbar Print button and context-menu entries for file, tab, editor, and selection contexts.
- Passed the file path through `env.windows.PLUGIN_FILE = ${file:path}` (saved first via `save: file`) and the selected text through standard input (`stdin: selection`).
- Bundled `scripts/print.ps1` and invoked it with `powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File ... -Source <file|selection> -Mode preview`; the manifest declares `command`, `args`, and `env` as Windows-only platform objects.
- Declared a `powershell` process permission without narrowing it to a script file.
- Built a dark WPF preview window with printer selection from `LocalPrintServer.GetPrintQueues()`, copies (1–99), portrait/landscape layout, page range (all, odd, even, or custom), color, duplex options discovered from `DuplexingCapability`, and print scale (10%–1000%).
- Regenerated the live `DocumentViewer` preview when settings change, with a 350 ms debounce on text inputs; hid the DocumentViewer Find bar and suppressed Ctrl+F; styled drop-downs so clicking anywhere opens the options with the arrow right-aligned.
- Implemented the `TextPrintSource` paginator that wraps long lines with `FormattedText` binary search, paginates by height, filters output pages by range, renders with `DrawingVisual`, applies print scale with `ScaleTransform`, and feeds both the `FixedDocument` preview and WPF `PrintDialog.PrintDocument`.
- Printed to the selected queue with the chosen copies, orientation, and duplexing without showing the system print dialog, and showed a message box on failure.
- Added PDF printing via WinRT `Windows.Data.Pdf` (96 DPI on-demand preview with a 24-page cache, 200 DPI pre-render for selected print pages, password prompt for encrypted PDFs, friendly messages for corrupt or unsupported files).
- Added image printing via WPF/WIC `BitmapDecoder` for PNG, JPEG, BMP, GIF, TIFF, ICO and other installed codecs; multi-frame TIFF/GIF frames become pages, EXIF orientations 1–8 are applied, and transparent images are composited onto white.
- Added `BitmapPrintSource` for PDF and images with automatic 90° rotation to match paper orientation, fit-without-upscale at 100%, center-anchored print scaling with page clipping, grayscale conversion, and page-range filtering.
- Refused unsupported binary files with a message instead of reading them as text; updated the plugin and README descriptions to list text, PDF, and image support.
