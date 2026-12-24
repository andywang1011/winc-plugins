# 系统打印

这个插件在 Winc 中打开一个打印预览窗口，用户可以在窗口内选择打印机、份数、布局、页面范围、颜色、双面打印和打印缩放，确认预览后直接点击「打印」输出整个文件或编辑器中选中的文本。文件支持纯文本、PDF 以及系统可解码的常见图片；选区始终按文本打印。插件是 Winc 声明式插件，本身不是可执行程序；它只声明命令，并调用系统已有的 `powershell.exe` 运行 `scripts/print.ps1`。

## 运行环境

- Windows 系统，且至少安装一台打印机。
- 系统 PATH 中能找到 `powershell`（Windows PowerShell 5.1）。
- Winc 0.3.978 或更高版本。
- 打印 PDF 使用系统自带的 WinRT `Windows.Data.Pdf`；打印图片使用 WPF/WIC 解码器。WebP、HEIC、AVIF 等格式依赖系统已安装对应图像扩展，否则会提示无法解码。

首次启用插件时，Winc 会要求批准 `powershell` 进程权限。清单中的 `permissions` 只声明 `kind: process` 与 `command: powershell`，不把权限限定到某个脚本文件。

## 安装

在 Winc 中打开「设置 → 插件 → 添加插件 → 从 git 地址安装」，填入仓库地址 `https://github.com/andywang1011/winc-plugins.git`，然后启用「系统打印」插件并批准 `powershell` 权限。

## 界面语言

插件清单提供一个 `language` 设置项「界面语言」，可选「跟随系统」「简体中文」「English」，默认「跟随系统」：

- 「跟随系统」按 Windows 显示语言判断：显示语言为中文时使用简体中文，否则使用 English。
- 打印预览窗口中的标题、设置项、按钮、错误消息，以及 WPF `DocumentViewer` 自带的工具栏文字，都跟随该设置切换语言。
- Winc 声明式插件无法读取 Winc 自身的界面语言，因此「跟随系统」只跟随 Windows 显示语言；若 Winc 内单独切换了语言而 Windows 显示语言未变，请在插件设置中显式选择界面语言。

## 命令

本插件只提供两条命令，二者都进入同一个预览窗口，并以 `-Mode preview` 运行：

| 命令 | 位置 | 打印内容 |
| --- | --- | --- |
| 打印文件 | 插件工具栏的「打印」按钮、命令面板、文件/标签/编辑器右键菜单 | 先保存文件，再读取 `PLUGIN_FILE` 指向的整个文件（文本 / PDF / 图片） |
| 打印选区 | 命令面板、编辑器/选区右键菜单 | 通过标准输入读取编辑器中所选的文本 |

两条命令对应的清单参数如下：

- 打印文件：`powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File ${plugin:dir}/scripts/print.ps1 -Source file -Mode preview -Language ${setting:language}`，并声明 `env.windows.PLUGIN_FILE = ${file:path}`、`cwd = ${file:dir}`、`in = background`、`save = file`。
- 打印选区：同一脚本，参数为 `-Source selection -Mode preview -Language ${setting:language}`，并声明 `in = background`、`stdin = selection`。

「打印文件」需要从文件、标签或编辑器上下文触发；文件夹右键菜单不提供当前文件，所以插件没有放到文件夹菜单里。当前文件路径通过环境变量传入，选区文本由标准输入传入，写法与 Winc 官方插件一致。

「打印文件」的工具栏按钮与文件/标签/编辑器菜单项通过 `when.extensions` 限定显示范围：只对常见文本/代码扩展名（如 `txt`、`md`、`json`、`yaml`、`xml`、`html`、`css`、`js`、`ts`、`py`、`go`、`rs`、`ps1` 等）、`pdf` 及支持的图片扩展名（`png`、`jpg`、`jpeg`、`bmp`、`gif`、`tif`、`tiff`、`ico`、`webp`、`heic`、`avif` 等）显示；其他扩展名和无扩展名文件不显示按钮与菜单项（命令面板中的命令与「打印选区」菜单不受此限制，脚本仍会对不支持的二进制给出提示）。

## 支持的文件类型

打印文件时按以下顺序识别来源：

1. 扩展名为 `.pdf` → 按 PDF 处理。
2. 扩展名为 `.png/.jpg/.jpeg/.jfif/.jpe/.bmp/.gif/.tif/.tiff/.ico/.webp/.heic/.heif/.avif/.wdp/.jxr` → 按图片处理。
3. 其他扩展名读取文件头：前 1 KB 内包含 `%PDF-` → PDF；匹配常见 PNG/JPEG/GIF/BMP/TIFF/WEBP 文件签名 → 图片；带 UTF-8/UTF-16/UTF-32 BOM 或呈无 BOM UTF-16 字节分布 → 按文本处理；前 4 KB 内出现 NUL 字节 → 判为不支持的二进制文件并提示；否则按纯文本读取。

不支持的文件类型（如压缩包、可执行文件等二进制）会弹出消息提示并退出，不再按文本读成乱码。Markdown 等文本文件仍按源码文本打印。

文本文件会先判断编码再读取：

- 有 BOM 时按 BOM 解码（UTF-8、UTF-16 LE/BE、UTF-32 LE/BE）。
- 无 BOM 时先按严格 UTF-8 解码；失败后尝试 GB18030（兼容 GBK、GB2312）；仍失败则回退到系统 ANSI 代码页。
- 无 BOM 的 UTF-16 文件按奇偶字节位置中 NUL 字节的分布判断字节序；含大量 ASCII 字符和中文混排的 UTF-16 文本可被识别，纯中文且无 BOM 的 UTF-16 文件可能无法识别。

因此 GBK/GB2312 中文文本无需转码即可正常打印；Shift-JIS、Big5 或西欧单字节等不在回退范围内的传统编码，建议先另存为 UTF-8。选区文本仍由 Winc 通过标准输入以 UTF-8 传入。

## 预览窗口与打印行为

打开命令后会显示一个最大化的 WPF 窗口：左侧是深色设置栏，右侧是 `DocumentViewer` 预览区，底部是「取消」与「打印」按钮。

左侧设置栏包含：

- 标题与「总数: N 张纸」，随设置实时更新（PDF 为页数，图片为帧数）。
- 打印机：列出本机所有打印队列（`LocalPrintServer.GetPrintQueues()`），默认选中系统默认打印机；没有默认打印机时选中第一台。
- 份数：1–99，默认 1。
- 布局：纵向 / 横向，默认纵向；横向时交换纸张宽高。PDF 与图片内容若横竖方向与纸张相反，会自动旋转 90° 适配；文本则在横向纸上重新排版。
- 页面：全部 / 仅奇数页 / 仅偶数页 / 自定义，默认全部。自定义输入框支持 `1-5、8、11-13` 这类写法，可用逗号、中文逗号、顿号或空格分隔，支持单页与 `a-b` 区间；没有匹配页时输出一页空白页。
- 颜色：颜色 / 黑白，默认颜色。文本模式下为黑色或深灰 `DimGray`；PDF 与图片模式下会把渲染结果转为灰度（透明区域先合成到白底），不更改打印机驱动的色彩模式。
- 双面打印：始终提供「单面打印」；只有当所选打印队列的 `DuplexingCapability` 报告支持时，才会额外出现「长边翻转」「短边翻转」。切换打印机时会重新探测可用选项。
- 打印缩放：10%–1000%，默认 100%，作用于打印内容而不是预览视图。PDF 与图片以「等比适应可打印区域」为 100% 基准，再按百分比乘算；超过 100% 时以页面中心为基准放大并裁切超出部分。份数或缩放输入非法时分别回退为 1 和 100%。

修改任意设置都会重新生成预览；文本输入类设置（份数、自定义页码、打印缩放）带 350 ms 防抖。预览使用 `DocumentViewer` 自带工具栏显示页码、翻页与缩放。下拉框使用自定义深色模板，点击下拉框任意位置都能展开选项，下箭头靠右显示。

点击「打印」后，插件按当前设置创建分页源，设置所选打印队列的 `PrintQueue`、`Copies`、`PageOrientation` 与 `Duplexing`，调用 WPF `PrintDialog.PrintDocument` 直接提交作业，不弹出系统打印对话框，提交后关闭窗口；出现异常时用消息框显示错误信息。打印作业名在打印文件时为文件名，在打印选区时为 `Winc 选区`（英文界面为 `Winc Selection`）。点击「取消」或关闭窗口不会提交任何任务。

## 分页与绘制实现

### 源读取

- 文件路径来自 `PLUGIN_FILE`，用 `Resolve-Path` 取得绝对路径；选区用 `[Console]::OpenStandardInput()` 按 UTF-8 读取。没有选中文本、未收到文件或没有可用打印机时，脚本按界面语言向标准错误输出提示（中文模式为「未收到选中的文本。」「未收到可打印的文件。」「未找到打印机。」，英文模式为 `No selected text was received.`、`No printable file was received.`、`No printer was found.`）并退出 1；其他加载/解码错误用消息框提示。
- 页面尺寸取自所选打印队列 `DefaultPrintTicket.PageMediaSize`；取不到时回退为 A4（793.7 × 1122.5），再按纵向/横向交换宽高。

### 文本（`TextPrintSource`）

- 按行绘制，字体固定为 Consolas 12（WPF 设备无关像素，约 9 pt），行高为字号的 1.35 倍，页边距上下左右均为 96（约 1 英寸）。
- 长行用 `FormattedText` 二分查找可容纳的最大字符数后拆行，不会在页面边缘被截断。
- 先按可用高度计算总页数，再按页面范围过滤，只输出选中的页面并连续编号；自定义范围无匹配时保留一页空白页。
- 预览用 `ToFixedDocument()` 生成 `FixedDocument`；打印把同一分页源交给 `PrintDocument`，每页用 `DrawingVisual` 与 `FormattedText` 绘制，缩放通过 `ScaleTransform` 实现。

### PDF（`Windows.Data.Pdf`）

- 通过 WinRT `StorageFile.GetFileFromPathAsync` → `PdfDocument.LoadFromFileAsync` → `GetPage(i).RenderToStreamAsync` 逐页渲染为位图，再用 WPF `BitmapFrame` 解码；PowerShell 5.1 通过 `System.WindowsRuntimeSystemExtensions.AsTask` 同步等待异步操作。
- 页面显示尺寸使用 `page.Size`（DIP，已包含 `/Rotate` 旋转效果）；页面渲染输出会按系统 DPI 缩放，代码按 `DestinationWidth = 页宽DIP × 目标DPI ÷ 系统DPI` 换算，系统 DPI 通过 `GetDpiForSystem` 获取。
- 预览按 96 DPI 渲染，页面进入 `DocumentViewer` 视口时才渲染，并用最多 24 页的预览缓存减少重复渲染；打印时只对选中的页面按 200 DPI 预渲染，避免大文档整本提前渲染。
- 加密 PDF 遇到密码错误（HRESULT `0x8007052B`）会弹出深色密码框，最多重试 3 次，取消则退出；损坏或非 PDF 文件（`E_FAIL`、`0x80048014`）提示「文件已损坏、格式无效或不受支持」。
- PDF 每页按位图绘制：100% 时等比缩放到可打印区域且不放大（小页保持原始比例居中），再乘以打印缩放，内容居中并按纸张边界裁切。

### 图片（WIC / `BitmapDecoder`）

- 用 `BitmapDecoder.Create(..., PreservePixelFormat, OnLoad)` 读取，支持 PNG、JPEG、BMP、GIF、TIFF、ICO 等 WIC 解码器；TIFF 与 GIF 的每一帧都会作为一页，逐帧使用各自的像素尺寸与 DPI。
- 读取 EXIF 方向（`System.Photo.Orientation`，1–8），用 `TransformedBitmap` 做旋转/镜像校正；对不支持元数据查询的格式（如 GIF）会捕获异常并按正常方向处理。
- 按像素尺寸与 DPI 换算自然尺寸（像素 ÷ DPI × 96 DIP）；透明区域先绘制白底再叠加图片，因此透明部分显示为白色；「黑白」按亮度公式转换并合成白底。
- 与 PDF 共用 `BitmapPrintSource` 的纸张方向、居中适配、打印缩放、灰度与页范围逻辑。

### 打印

- 清单中的 `-Mode` 只接受 `preview`，不保留直接弹出系统打印对话框的旧模式。
- 点击「打印」时，文本直接用 `TextPrintSource`；PDF 先按 200 DPI 渲染选中页，图片直接使用解码帧，再构造 `BitmapPrintSource.CreateForPrint` 交给 `PrintDialog.PrintDocument`；等待期间光标显示为忙状态。

## 验证

- `scripts/print.ps1` 通过 PowerShell 语法解析（0 错误），并保留 UTF-8 BOM，便于 Windows PowerShell 5.1 正确读取中文界面标签。
- `winc plugin check plugins/printer` 退出码为 0。
- 界面语言：分别以 `-Language en-US`、`-Language zh-CN`、`-Language auto` 启动真实窗口，用 UI Automation 读取窗口标题与控件名称：`en-US` 下标题为 `Print`，可见标签为 `Cancel`、`Print`、`Total: 1 page(s)`、`Printer`、`Copies`、`Layout`、`Portrait`、`Landscape`、`Pages`、`All`、`Odd pages only`、`Even pages only`、`Custom`、`Color`、`Two-sided printing`、`Print scale`，`DocumentViewer` 内置工具栏为 `Copy`、`Increase Zoom`、`Decrease Zoom`、`Zoom`、`Page Width`、`Fit Pages` 等；`zh-CN` 下为 `打印`、`总数: 1 张纸`、`打印机`、`份数`、`布局`、`页面`、`双面打印`、`打印缩放` 与中文内置工具栏；`auto` 在本机中文 Windows 显示语言下解析为 `zh-CN`。三种方式窗口均正常打开、自动关闭后退出码为 0，标准错误为空。
- 组件级测试（复用脚本真实函数与内联 C# 类）：
  - 文件识别：`.pdf`→pdf、`.png/.jpg`→image、`.ps1`→text、含 NUL 的二进制→binary。
  - PDF 4 页混合纸张（A4 纵/横、A5、A3）：页数、逐页尺寸与页面映射正确；横向页在纵向纸上自动旋转 90° 渲染；自定义范围 `2` 输出 1 页、仅奇数页输出 2 页、自定义 `99` 输出 1 页空白页；彩色 PDF 黑白模式彩色像素为 0；加密 PDF 正确密码可打开、错误密码命中 `0x8007052B`、截断 PDF 命中损坏判断。
  - 30 页 PDF 预览：创建文档约 3 ms，显示后约 0.19 s 仅渲染当前可见页；翻到第 30 页后该页才被渲染并加入缓存。
  - 200 DPI 打印渲染输出 A4 为 1653×2339 像素，预渲染位图能通过 `BitmapPrintSource` 正常分页绘制。
  - 图片：带 150 DPI 的 PNG 换算为 76.8×51.2 DIP；多页 TIFF 3 帧尺寸分别为 240×160、240×160、76.8×51.2；GIF 2 帧；EXIF 方向 1–8 的四象限颜色验证全部通过；透明区域合成后接近白色；灰度模式彩色像素为 0；图片 100% 与 200% 缩放绘制尺寸约为 200×100 与 400×200。
  - 文本文件回归：仍使用 `TextPrintSource`，分页与绘制正常。
  - 文本编码识别：对 GBK、UTF-8（有/无 BOM）、UTF-16 LE/BE（有/无 BOM）、UTF-32 LE（带 BOM）、纯 ASCII、空文件和二进制样本测试 `Get-FileKind` 与 `Read-TextFileLines`，各编码解码结果与原文一致，只有二进制判为二进制；GBK 文件通过真实窗口冒烟测试，正常打开并生成 1 页预览。
- 完整脚本窗口冒烟测试：分别用 PDF、多页 TIFF、文本文件启动 `print.ps1` 真实窗口，均成功创建 `FixedDocument` 预览、显示正确总页数并渲染首页；随后自动关闭窗口，退出码 0。
- 在 Winc 中使用 PDF24 虚拟打印机实测「打印文件」与「打印选区」，两条命令均成功运行并完成打印。

## 已知限制

- 只支持 Windows 10/11；PDF 渲染依赖 `Windows.Data.Pdf`。
- 文本仍按纯文本按行绘制，不保留富文本排版、Markdown 渲染结果、表格和页眉页脚；Markdown 文件按源码文本打印。
- 文本编码回退顺序为 BOM → 严格 UTF-8 → GB18030 → 系统 ANSI 代码页；Shift-JIS、Big5 等编码不在回退范围内，可能显示为替代字符；无 BOM 且几乎不含 ASCII 的 UTF-16 文本也无法可靠识别。
- PDF 按位图打印，不保留矢量与可选中文本，清晰度受 200 DPI 固定值限制；复杂或畸形 PDF 可能渲染失败并在该页显示错误信息。
- WebP、HEIC/HEIF、AVIF 等格式取决于系统已安装的 WIC 扩展；未安装时会提示无法解码。
- 图片与 PDF 在 100% 缩放时只缩小不放大；超过 100% 的缩放以页面中心放大并裁切超出部分；PDF/图片打印区域不额外加页边距（与文本的 96 页边距不同）。
- 密码保护的 PDF 每次打印都会要求在脚本弹出的密码框中输入密码；暂不支持保存密码或处理权限限制型 PDF。
- 份数、双面等设置的最终效果取决于打印机驱动与设备能力；双面翻转选项仅在驱动声明支持时显示。
- 未保存的文档由 `save: file` 先保存；未命名文档无法通过文件路径打印。
- 打印文件与打印选区都只列出本机打印队列，不提供系统打印对话框。
- 界面语言只提供简体中文与 English；「跟随系统」只判断 Windows 显示语言，不读取 Winc 自身的语言配置。

## 参考

- Winc. "18. 插件." *Winc 操作手册*, winc.si/zh-cn/manual/plugins/. Accessed 22 Dec. 2026.
- DEEIX-AI. "winc.docker/plugin.json." *winc-plugins 仓库*, github.com/DEEIX-AI/winc-plugins/blob/main/plugins/winc.docker/plugin.json. Accessed 22 Dec. 2026.
- DEEIX-AI. "winc.github/plugin.json." *winc-plugins 仓库*, github.com/DEEIX-AI/winc-plugins/blob/main/plugins/winc.github/plugin.json. Accessed 22 Dec. 2026.
- Microsoft. "DocumentViewer Class." *Microsoft Learn*, learn.microsoft.com/dotnet/desktop/wpf/controls/documentviewer. Accessed 23 Dec. 2026.
- Microsoft. "PrintDialog Class (System.Windows.Controls)." *Microsoft Learn*, learn.microsoft.com/dotnet/api/system.windows.controls.printdialog. Accessed 23 Dec. 2026.
- Microsoft. "DocumentPaginator Class." *Microsoft Learn*, learn.microsoft.com/dotnet/api/system.windows.documents.documentpaginator. Accessed 23 Dec. 2026.
- Microsoft. "FormattedText Class." *Microsoft Learn*, learn.microsoft.com/dotnet/api/system.windows.media.formattedtext. Accessed 23 Dec. 2026.
- Microsoft. "LocalPrintServer Class." *Microsoft Learn*, learn.microsoft.com/dotnet/api/system.printing.localprintserver. Accessed 23 Dec. 2026.
- Microsoft. "Windows.Data.Pdf Namespace." *Microsoft Learn*, learn.microsoft.com/uwp/api/windows.data.pdf. Accessed 23 Dec. 2026.
- Microsoft. "BitmapDecoder Class." *Microsoft Learn*, learn.microsoft.com/dotnet/api/system.windows.media.imaging.bitmapdecoder. Accessed 23 Dec. 2026.
