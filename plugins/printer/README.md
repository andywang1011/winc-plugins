# System Print

This plugin opens a print preview window inside Winc where the user can choose a printer, copy count, layout, page range, color, duplex printing, and print scale, then click Print to send the whole file or the selected text in the editor to the printer. Files may be plain text, PDF, or common images decodable by the system; selections are always printed as text. The plugin is a Winc declarative plugin and is not itself an executable; it only declares commands and starts the system-installed `powershell.exe` to run `scripts/print.ps1`.

## Requirements

- Windows with at least one printer installed.
- `powershell` available on PATH (Windows PowerShell 5.1).
- Winc 0.3.978 or newer.
- PDF printing uses the built-in WinRT `Windows.Data.Pdf`; images use WPF/WIC codecs. WebP, HEIC, AVIF and similar formats depend on the corresponding image extensions being installed in Windows; otherwise decoding fails with a message.

On first enable, Winc asks for `powershell` process permission. The manifest declares only `kind: process` with `command: powershell` and does not narrow the permission to a script file.

## Installation

In Winc, open Settings → Plugins → Add Plugin → Install from Git URL, enter the repository URL `https://github.com/andywang1011/winc-plugins.git`, then enable the System Print plugin and approve the `powershell` permission.

## Commands

The plugin provides only two commands. Both open the same preview window and run with `-Mode preview`:

| Command | Locations | Content printed |
| --- | --- | --- |
| Print File | The Print button on the plugin toolbar, command palette, and file/tab/editor context menus | Saves the file first, then reads the whole file from `PLUGIN_FILE` (text / PDF / image) |
| Print Selection | Command palette and editor/selection context menus | Reads the text selected in the editor from standard input |

The corresponding manifest arguments are:

- Print File: `powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File ${plugin:dir}/scripts/print.ps1 -Source file -Mode preview`, with `env.windows.PLUGIN_FILE = ${file:path}`, `cwd = ${file:dir}`, `in = background`, and `save = file`.
- Print Selection: the same script with `-Source selection -Mode preview`, plus `in = background` and `stdin = selection`.

Print File must be triggered from a file, tab, or editor context. The folder context menu does not provide a current file, so the plugin is not placed there. The file path is passed through an environment variable and the selected text through standard input, matching the pattern used by the official Winc plugins.

The Print File toolbar button and file/tab/editor menu entries are scoped with `when.extensions`: they appear only for common text/code extensions (such as `txt`, `md`, `json`, `yaml`, `xml`, `html`, `css`, `js`, `ts`, `py`, `go`, `rs`, `ps1`, etc.), `pdf`, and the supported image extensions (`png`, `jpg`, `jpeg`, `bmp`, `gif`, `tif`, `tiff`, `ico`, `webp`, `heic`, `avif`, etc.). Other extensions and extensionless files show no button or menu entry; the command palette entry and the Print Selection menu are unaffected, and the script still reports unsupported binaries.

## Supported file types

Print File detects the source in this order:

1. Extension `.pdf` → treat as PDF.
2. Extension `.png/.jpg/.jpeg/.jfif/.jpe/.bmp/.gif/.tif/.tiff/.ico/.webp/.heic/.heif/.avif/.wdp/.jxr` → treat as image.
3. For other extensions the header is inspected: `%PDF-` within the first 1 KB → PDF; common PNG/JPEG/GIF/BMP/TIFF/WEBP signatures → image; a NUL byte within the first 4 KB → unsupported binary (shown as a message); otherwise plain text.

Unsupported binary files (archives, executables, etc.) show a message and exit instead of being read as garbled text. Text files such as Markdown are still printed as source text.

## Preview window and printing behavior

Running either command opens a maximized WPF window with a dark settings panel on the left, a `DocumentViewer` preview on the right, and Cancel and Print buttons at the bottom.

The settings panel contains:

- A title and a `总数: N 张纸` (total sheets) counter that updates as settings change (page count for PDF, frame count for images).
- Printer: lists all local print queues (`LocalPrintServer.GetPrintQueues()`), preselecting the system default printer, or the first queue when no default is set.
- Copies: 1–99, default 1.
- Layout: Portrait / Landscape, default Portrait; Landscape swaps the paper width and height. PDF and image content is automatically rotated 90° when its orientation is opposite to the paper; text reflows on the landscape page.
- Pages: All / Odd pages only / Even pages only / Custom, default All. The custom field accepts ranges such as `1-5、8、11-13`, separated by commas, full-width commas, enumeration commas (、), or spaces, with single pages and `a-b` ranges supported. If a custom range matches nothing, one blank page is output.
- Color: Color / Black and white, default Color. For text it selects black or `DimGray`; for PDF and images the rendered bitmap is converted to grayscale (transparent areas are composited onto white first). It does not change the printer driver's color mode.
- Duplex: One-sided is always offered; Long edge flip and Short edge flip appear only when the selected print queue's `DuplexingCapability` reports support. The options are probed again when the printer changes.
- Print scale: 10%–1000%, default 100%, applied to printed content instead of the preview view. For PDF and images, 100% means "fit proportionally inside the printable area" and the percentage multiplies that; above 100% content is enlarged around the page center and clipped at the page edges. Invalid copies or scale values fall back to 1 and 100%.

Changing any setting regenerates the preview; text input settings (copies, custom pages, print scale) use a 350 ms debounce. The preview uses the built-in `DocumentViewer` toolbar for page numbers, navigation, and zoom. Drop-downs use a custom dark template: clicking anywhere on a drop-down opens its options, with the arrow aligned to the right.

Clicking Print builds a paginator from the current settings, sets `PrintQueue`, `Copies`, `PageOrientation`, and `Duplexing` on the chosen printer, and calls the WPF `PrintDialog.PrintDocument` directly without showing the system print dialog. The window closes after submitting, and any exception is displayed in a message box. The print job name is the file name for Print File and `Winc Selection` for Print Selection. Clicking Cancel or closing the window submits no job.

## Pagination and rendering

### Source loading

- The file path comes from `PLUGIN_FILE` and is resolved to an absolute path with `Resolve-Path`; selections are read as UTF-8 from `[Console]::OpenStandardInput()`. Empty selection prints `No selected text was received.` and exits 1; a missing file prints `No printable file was received.`; no available printer prints `No printer was found.`, each exiting 1. Other load/decode errors are shown in a message box.
- Page size comes from the selected print queue's `DefaultPrintTicket.PageMediaSize`, falling back to A4 (793.7 × 1122.5) and swapping width and height for Landscape.

### Text (`TextPrintSource`)

- Output is plain text drawn line by line in Consolas 12 (WPF device-independent pixels, about 9 pt), with a line height of 1.35 times the font size and 96 margins on all four sides (about 1 inch).
- Long lines are wrapped by binary-searching the largest substring that fits with `FormattedText`, so they are not clipped at the page edge.
- It first paginates by available height, then filters by page range, outputting only the selected pages renumbered consecutively; if a custom range matches no page, one blank page is kept.
- The preview is built with `ToFixedDocument()` as a `FixedDocument`; printing hands the same paginator to `PrintDocument`. Each page is drawn with a `DrawingVisual` and `FormattedText`, and scaling uses a `ScaleTransform`.

### PDF (`Windows.Data.Pdf`)

- Pages are rendered through WinRT `StorageFile.GetFileFromPathAsync` → `PdfDocument.LoadFromFileAsync` → `GetPage(i).RenderToStreamAsync` into bitmaps, decoded with WPF `BitmapFrame`; PowerShell 5.1 waits synchronously via `System.WindowsRuntimeSystemExtensions.AsTask`.
- Page display size uses `page.Size` (DIP, already including `/Rotate`); rendered output scales with the system DPI, so the script computes `DestinationWidth = pageWidthDIP × targetDPI ÷ systemDPI`, reading system DPI through `GetDpiForSystem`.
- Preview renders at 96 DPI when a page enters the `DocumentViewer` viewport, with a 24-page preview cache; printing pre-renders only the selected pages at 200 DPI, avoiding eager rendering of the whole document.
- Password-protected PDFs (`HRESULT 0x8007052B`) show a dark password dialog with up to 3 attempts; Cancel quits. Corrupt or non-PDF files (`E_FAIL`, `0x80048014`) show "file is damaged, invalid, or unsupported".
- Each PDF page is drawn as a bitmap: at 100% it is scaled proportionally to fit the printable area without upscaling (small pages keep their relative size and stay centered), then multiplied by the print scale, centered and clipped to the page bounds.

### Images (WIC / `BitmapDecoder`)

- Decoded with `BitmapDecoder.Create(..., PreservePixelFormat, OnLoad)`, supporting PNG, JPEG, BMP, GIF, TIFF, ICO and other WIC decoders; every frame of a TIFF or GIF becomes a page, using that frame's pixel size and DPI.
- EXIF orientation (`System.Photo.Orientation`, 1–8) is applied via `TransformedBitmap` rotation/mirroring; formats that do not support metadata queries (such as GIF) fall back to normal orientation.
- Natural size is derived from pixels and DPI (pixels ÷ DPI × 96 DIP). Transparent areas are drawn over white first, so they appear white; Black and white converts by luminance and composites onto white.
- Shares `BitmapPrintSource`'s paper orientation, centered fit, print scale, grayscale, and page-range logic with PDF.

### Printing

- The manifest's `-Mode` accepts only `preview`; the old direct system-print-dialog mode has been removed.
- On Print, text uses `TextPrintSource`; PDF pre-renders selected pages at 200 DPI, images reuse decoded frames, and `BitmapPrintSource.CreateForPrint` is passed to `PrintDialog.PrintDocument`; the cursor shows busy while preparing.

## Verification

- `scripts/print.ps1` parses in PowerShell with 0 errors and keeps its UTF-8 BOM so Windows PowerShell 5.1 reads the Chinese UI labels correctly.
- `winc plugin check plugins/printer` exits with code 0.
- Component tests reusing the script's real functions and inline C# classes:
  - File detection: `.pdf`→pdf, `.png/.jpg`→image, `.ps1`→text, a binary containing NUL→binary.
  - A 4-page mixed PDF (A4 portrait/landscape, A5, A3) produced the right count, per-page sizes, and mapping; the landscape page rotated 90° on portrait paper; custom range `2` produced 1 page, odd pages produced 2, custom `99` produced 1 blank page; a color PDF in Black and white mode had 0 colored pixels; the encrypted PDF opened with the right password, the wrong password matched `0x8007052B`, and the truncated file matched the corrupt check.
  - A 30-page PDF built the preview document in about 3 ms, and after showing took about 0.19 s while rendering only the visible page; navigating to page 30 then rendered and cached that page.
  - 200 DPI print rendering produced 1653×2339 pixels for A4, and the pre-rendered bitmap paginated and drew correctly through `BitmapPrintSource`.
  - Images: a 150 DPI PNG measured 76.8×51.2 DIP; a multi-page TIFF had 3 frames of 240×160, 240×160, and 76.8×51.2; GIF had 2 frames; all EXIF orientations 1–8 passed the four-quadrant color check; transparent areas composited near white; grayscale mode had 0 colored pixels; image scaling at 100% and 200% drew about 200×100 and 400×200.
  - Text regression: still uses `TextPrintSource` and paginates/draws normally.
- Full-script window smoke tests with a PDF, a multi-page TIFF, and a text file all opened the real `print.ps1` window, created a `FixedDocument` preview with the right total, rendered the first page, then auto-closed with exit code 0.
- Both Print File and Print Selection were tested in Winc with the PDF24 virtual printer and ran and printed successfully.

## Known limitations

- Windows 10/11 only; PDF rendering depends on `Windows.Data.Pdf`.
- Text is still printed as plain text line by line; rich formatting, rendered Markdown, tables, and headers or footers are not preserved. Markdown files are printed as source text.
- PDF is printed as bitmaps, so vector content and selectable text are not preserved and sharpness is limited by the fixed 200 DPI; complex or malformed PDFs may fail to render and show an error on that page.
- WebP, HEIC/HEIF, AVIF and similar formats depend on installed WIC extensions; decoding shows an error when they are missing.
- PDF and images only shrink, never enlarge, at 100%; scaling above 100% enlarges around the page center and clips the overflow; PDF/image printing adds no extra page margin (unlike the 96-unit margin used for text).
- Password-protected PDFs prompt for a password on every print; saved passwords and permission-restricted PDFs are not supported.
- The final effect of copies and duplex settings depends on the printer driver and device capabilities; duplex flip options appear only when reported as supported.
- Unsaved documents are saved first by `save: file`; an unnamed document cannot be printed by file path.
- Both Print File and Print Selection list only local print queues and do not show the system print dialog.

## References

- Winc. "18. 插件." *Winc 操作手册*, winc.si/zh-cn/manual/plugins/. Accessed 22 Dec. 2026.
- DEEIX-AI. "winc.docker/plugin.json." *winc-plugins repository*, github.com/DEEIX-AI/winc-plugins/blob/main/plugins/winc.docker/plugin.json. Accessed 22 Dec. 2026.
- DEEIX-AI. "winc.github/plugin.json." *winc-plugins repository*, github.com/DEEIX-AI/winc-plugins/blob/main/plugins/winc.github/plugin.json. Accessed 22 Dec. 2026.
- Microsoft. "DocumentViewer Class." *Microsoft Learn*, learn.microsoft.com/dotnet/desktop/wpf/controls/documentviewer. Accessed 23 Dec. 2026.
- Microsoft. "PrintDialog Class (System.Windows.Controls)." *Microsoft Learn*, learn.microsoft.com/dotnet/api/system.windows.controls.printdialog. Accessed 23 Dec. 2026.
- Microsoft. "DocumentPaginator Class." *Microsoft Learn*, learn.microsoft.com/dotnet/api/system.windows.documents.documentpaginator. Accessed 23 Dec. 2026.
- Microsoft. "FormattedText Class." *Microsoft Learn*, learn.microsoft.com/dotnet/api/system.windows.media.formattedtext. Accessed 23 Dec. 2026.
- Microsoft. "LocalPrintServer Class." *Microsoft Learn*, learn.microsoft.com/dotnet/api/system.printing.localprintserver. Accessed 23 Dec. 2026.
- Microsoft. "Windows.Data.Pdf Namespace." *Microsoft Learn*, learn.microsoft.com/uwp/api/windows.data.pdf. Accessed 23 Dec. 2026.
- Microsoft. "BitmapDecoder Class." *Microsoft Learn*, learn.microsoft.com/dotnet/api/system.windows.media.imaging.bitmapdecoder. Accessed 23 Dec. 2026.
