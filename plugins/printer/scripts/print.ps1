#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidateSet('file', 'selection')]
    [string]$Source = 'file',
    [ValidateSet('preview')]
    [string]$Mode = 'preview',
    [ValidateSet('auto', 'zh-CN', 'en-US')]
    [string]$Language = 'auto'
)

# ---------- 界面语言：插件设置传入；auto 跟随 Windows 显示语言 ----------
$script:uiText = @{
    'zh-CN' = @{
        AppTitle = '打印'
        PasswordTitle = '打印 - 输入密码'
        PasswordPrompt = '该 PDF 已加密，请输入打开密码：'
        Cancel = '取消'
        Ok = '确定'
        OperationTimeout = '操作超时'
        TooManyPasswordAttempts = '密码输入错误次数过多，无法打开该 PDF。'
        WrongPassword = '密码不正确，请重试。'
        FileNotFound = '找不到文件：{0}'
        PdfOpenInvalid = '无法打开该 PDF：文件已损坏、格式无效或不受支持。'
        PdfOpenFailed = '无法打开该 PDF：{0}'
        PdfNoPages = '该 PDF 不包含可打印的页面。'
        PdfPageRenderFailed = 'PDF 第 {0} 页渲染失败：{1}'
        ImageDecodeFailed = "无法解码该图片：{0}`n`n若为 WebP/HEIC/AVIF 等格式，需要系统已安装对应的图像扩展。"
        ImageNoFrames = '该图片不包含可打印的帧。'
        NoSelectedText = '未收到选中的文本。'
        NoPrintableFile = '未收到可打印的文件。'
        UnsupportedFile = "不支持打印该文件类型：仅支持文本文件、PDF 与常见图片（PNG/JPG/BMP/GIF/TIFF/ICO 等）。`n`n{0}"
        SelectionDocumentName = 'Winc 选区'
        NoPrinterFound = '未找到打印机。'
        Printer = '打印机'
        Copies = '份数'
        Layout = '布局'
        Portrait = '纵向'
        Landscape = '横向'
        Pages = '页面'
        AllPages = '全部'
        OddPages = '仅奇数页'
        EvenPages = '仅偶数页'
        CustomPages = '自定义'
        RangeHint = '例如 1-5、8、11-13'
        Color = '颜色'
        ColorOption = '颜色'
        MonochromeOption = '黑白'
        Duplex = '双面打印'
        OneSided = '单面打印'
        LongEdge = '长边翻转'
        ShortEdge = '短边翻转'
        Scale = '打印缩放'
        TotalPages = '总数: {0} 张纸'
        RenderErrorPrefix = '无法渲染此页：'
    }
    'en-US' = @{
        AppTitle = 'Print'
        PasswordTitle = 'Print - Enter Password'
        PasswordPrompt = 'This PDF is encrypted. Enter the open password:'
        Cancel = 'Cancel'
        Ok = 'OK'
        OperationTimeout = 'The operation timed out.'
        TooManyPasswordAttempts = 'Too many incorrect password attempts. The PDF cannot be opened.'
        WrongPassword = 'Incorrect password. Try again.'
        FileNotFound = 'File not found: {0}'
        PdfOpenInvalid = 'Cannot open the PDF: the file is damaged, invalid, or unsupported.'
        PdfOpenFailed = 'Cannot open the PDF: {0}'
        PdfNoPages = 'This PDF contains no printable pages.'
        PdfPageRenderFailed = 'Failed to render PDF page {0}: {1}'
        ImageDecodeFailed = "Cannot decode the image: {0}`n`nFormats such as WebP, HEIC, or AVIF require the corresponding image extension to be installed in Windows."
        ImageNoFrames = 'This image contains no printable frames.'
        NoSelectedText = 'No selected text was received.'
        NoPrintableFile = 'No printable file was received.'
        UnsupportedFile = "This file type cannot be printed: only text files, PDF, and common images (PNG/JPG/BMP/GIF/TIFF/ICO, etc.) are supported.`n`n{0}"
        SelectionDocumentName = 'Winc Selection'
        NoPrinterFound = 'No printer was found.'
        Printer = 'Printer'
        Copies = 'Copies'
        Layout = 'Layout'
        Portrait = 'Portrait'
        Landscape = 'Landscape'
        Pages = 'Pages'
        AllPages = 'All'
        OddPages = 'Odd pages only'
        EvenPages = 'Even pages only'
        CustomPages = 'Custom'
        RangeHint = 'e.g. 1-5, 8, 11-13'
        Color = 'Color'
        ColorOption = 'Color'
        MonochromeOption = 'Grayscale'
        Duplex = 'Two-sided printing'
        OneSided = 'One-sided'
        LongEdge = 'Flip on long edge'
        ShortEdge = 'Flip on short edge'
        Scale = 'Print scale'
        TotalPages = 'Total: {0} page(s)'
        RenderErrorPrefix = 'Cannot render this page: '
    }
}
$uiChoice = $Language
if ($uiChoice -ne 'zh-CN' -and $uiChoice -ne 'en-US') {
    $uiCulture = [System.Globalization.CultureInfo]::CurrentUICulture
    if ($uiCulture.TwoLetterISOLanguageName -eq 'zh') { $uiChoice = 'zh-CN' } else { $uiChoice = 'en-US' }
}
$script:S = $script:uiText[$uiChoice]
$script:uiCultureInfo = [System.Globalization.CultureInfo]::GetCultureInfo($uiChoice)
[System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:uiCultureInfo
[System.Threading.Thread]::CurrentThread.CurrentCulture = $script:uiCultureInfo

$ErrorActionPreference = 'Stop'
[void][Reflection.Assembly]::Load('System.Printing, Version=4.0.0.0, Culture=neutral, PublicKeyToken=31bf3856ad364e35')
[void][Reflection.Assembly]::Load('ReachFramework, Version=4.0.0.0, Culture=neutral, PublicKeyToken=31bf3856ad364e35')
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

# ---------- 自定义分页源：按打印缩放绘制并只输出选中页 ----------
$csharp = @'
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text.RegularExpressions;
using System.Windows;
using System.Windows.Documents;
using System.Windows.Media;
using System.Windows.Media.Imaging;

public sealed class TextPrintSource : DocumentPaginator, IDocumentPaginatorSource
{
    public DocumentPaginator DocumentPaginator { get { return this; } }

    private sealed class VisualHost : FrameworkElement
    {
        private readonly Visual _visual;
        private readonly Size _size;
        public VisualHost(Visual visual, Size size) { _visual = visual; _size = size; AddVisualChild(visual); }
        protected override int VisualChildrenCount { get { return 1; } }
        protected override Visual GetVisualChild(int index) { return _visual; }
        protected override Size MeasureOverride(Size availableSize) { return _size; }
        protected override Size ArrangeOverride(Size finalSize) { return finalSize; }
    }

    private readonly List<string> _segments = new List<string>();
    private readonly List<int[]> _pages = new List<int[]>();
    private readonly Size _pageSize;
    private readonly double _scale, _marginLeft, _marginTop, _fontSize, _lineHeight;
    private readonly string _fontFamily;
    private readonly Brush _brush;

    public int LogicalPageCount { get; private set; }

    public FixedDocument ToFixedDocument()
    {
        var fd = new FixedDocument();
        fd.DocumentPaginator.PageSize = _pageSize;
        for (int i = 0; i < _pages.Count; i++)
        {
            var page = new FixedPage();
            page.Width = _pageSize.Width;
            page.Height = _pageSize.Height;
            page.Children.Add(new VisualHost(BuildVisual(i), _pageSize));
            fd.Pages.Add(new PageContent { Child = page });
        }
        return fd;
    }

    public TextPrintSource(
        string[] lines,
        double scale,
        Size pageSize,
        double marginLeft, double marginTop, double marginRight, double marginBottom,
        double fontSize, string fontFamily, bool monochrome,
        string pageMode, string rangeText)
    {
        _scale = scale > 0 ? scale : 1.0;
        _pageSize = pageSize;
        _marginLeft = marginLeft;
        _marginTop = marginTop;
        _fontSize = fontSize;
        _fontFamily = fontFamily;
        _lineHeight = fontSize * 1.35;
        _brush = monochrome ? Brushes.DimGray : Brushes.Black;

        double maxW = (pageSize.Width - marginLeft - marginRight) / _scale - 4.0;
        double bottom = (pageSize.Height - marginTop - marginBottom) / _scale;
        if (maxW < 1.0) maxW = 1.0;
        if (bottom < _lineHeight) bottom = _lineHeight;

        foreach (string raw in lines)
        {
            string t = raw ?? String.Empty;
            if (t.Length == 0) { _segments.Add(String.Empty); continue; }
            int start = 0;
            while (start < t.Length)
            {
                int lo = 1, hi = t.Length - start, best = 0;
                while (lo <= hi)
                {
                    int mid = (lo + hi) / 2;
                    if (Measure(t.Substring(start, mid)) <= maxW) { best = mid; lo = mid + 1; }
                    else { hi = mid - 1; }
                }
                if (best < 1) best = 1;
                _segments.Add(t.Substring(start, best));
                start += best;
            }
        }

        var ranges = new List<int[]>();
        int cursor = 0;
        while (cursor < _segments.Count)
        {
            double y = 0.0;
            int count = 0;
            while ((cursor + count) < _segments.Count && (y + _lineHeight) <= bottom)
            {
                y += _lineHeight;
                count++;
            }
            if (count < 1) count = 1;
            ranges.Add(new int[] { cursor, count });
            cursor += count;
        }
        if (ranges.Count == 0) ranges.Add(new int[] { 0, 0 });
        LogicalPageCount = ranges.Count;

        for (int i = 0; i < ranges.Count; i++)
        {
            if (IsSelected(i + 1, pageMode, rangeText))
            {
                _pages.Add(ranges[i]);
            }
        }
        if (_pages.Count == 0) _pages.Add(new int[] { 0, 0 });
    }

    private double Measure(string text)
    {
        var ft = new FormattedText(text, CultureInfo.InvariantCulture, FlowDirection.LeftToRight,
            new Typeface(_fontFamily), _fontSize, Brushes.Black, 1.0);
        return ft.Width;
    }

    private static bool InSpec(int page, string spec)
    {
        if (String.IsNullOrWhiteSpace(spec)) return true;
        foreach (string chunk in spec.Split(new char[] { ',', '\uFF0C', '\u3001', ' ' },
            StringSplitOptions.RemoveEmptyEntries))
        {
            string part = chunk.Trim();
            Match single = Regex.Match(part, @"^(\d+)$");
            if (single.Success)
            {
                if (Int32.Parse(single.Groups[1].Value, CultureInfo.InvariantCulture) == page) return true;
                continue;
            }
            Match range = Regex.Match(part, @"^(\d+)\s*-\s*(\d+)$");
            if (range.Success)
            {
                int a = Int32.Parse(range.Groups[1].Value, CultureInfo.InvariantCulture);
                int b = Int32.Parse(range.Groups[2].Value, CultureInfo.InvariantCulture);
                if (page >= Math.Min(a, b) && page <= Math.Max(a, b)) return true;
            }
        }
        return false;
    }

    private static bool IsSelected(int page, string mode, string rangeText)
    {
        switch (mode)
        {
            case "odd": return (page % 2 == 1);
            case "even": return (page % 2 == 0);
            case "custom": return InSpec(page, rangeText);
            default: return true;
        }
    }

    public override bool IsPageCountValid { get { return true; } }
    public override int PageCount { get { return _pages.Count; } }
    public override Size PageSize { get { return _pageSize; } set { } }
    public override IDocumentPaginatorSource Source { get { return this; } }

    private DrawingVisual BuildVisual(int pageNumber)
    {
        int[] range = _pages[pageNumber];
        var visual = new DrawingVisual();
        using (DrawingContext dc = visual.RenderOpen())
        {
            dc.PushTransform(new ScaleTransform(_scale, _scale));
            double x = _marginLeft / _scale;
            double y = _marginTop / _scale;
            for (int k = 0; k < range[1]; k++)
            {
                string text = _segments[range[0] + k];
                var ft = new FormattedText(text, CultureInfo.InvariantCulture, FlowDirection.LeftToRight,
                    new Typeface(_fontFamily), _fontSize, _brush, 1.0);
                dc.DrawText(ft, new Point(x, y));
                y += _lineHeight;
            }
            dc.Pop();
        }
        return visual;
    }

    public override DocumentPage GetPage(int pageNumber)
    {
        if (pageNumber < 0 || pageNumber >= _pages.Count) return DocumentPage.Missing;
        return new DocumentPage(BuildVisual(pageNumber), _pageSize, new Rect(_pageSize), new Rect(_pageSize));
    }
}

public sealed class BitmapPrintSource : DocumentPaginator, IDocumentPaginatorSource
{
    public DocumentPaginator DocumentPaginator { get { return this; } }

    private sealed class VisualHost : FrameworkElement
    {
        private readonly Visual _visual;
        private readonly Size _size;
        public VisualHost(Visual visual, Size size) { _visual = visual; _size = size; AddVisualChild(visual); }
        protected override int VisualChildrenCount { get { return 1; } }
        protected override Visual GetVisualChild(int index) { return _visual; }
        protected override Size MeasureOverride(Size availableSize) { return _size; }
        protected override Size ArrangeOverride(Size finalSize) { return finalSize; }
    }

    public static string RenderErrorPrefix = "Cannot render this page: ";

    private readonly Func<int, bool, BitmapSource> _provider;
    private readonly BitmapSource[] _preloaded;
    private readonly double[] _srcW, _srcH;
    private readonly int[] _indices;
    private readonly double _scale;
    private readonly Size _pageSize;
    private readonly bool _monochrome;

    public int LogicalPageCount { get; private set; }

    private BitmapPrintSource(Func<int, bool, BitmapSource> provider, BitmapSource[] preloaded,
        int[] indices, double[] srcWidths, double[] srcHeights,
        double scale, Size pageSize, bool monochrome, int logicalCount)
    {
        _provider = provider; _preloaded = preloaded; _indices = indices;
        _srcW = srcWidths; _srcH = srcHeights;
        _scale = scale > 0 ? scale : 1.0;
        _pageSize = pageSize;
        _monochrome = monochrome;
        LogicalPageCount = logicalCount;
    }

    public static BitmapPrintSource CreatePreview(Func<int, bool, BitmapSource> provider,
        double[] srcWidths, double[] srcHeights, double scale, Size pageSize, bool monochrome,
        string pageMode, string rangeText)
    {
        var sel = new List<int>();
        for (int i = 0; i < srcWidths.Length; i++)
            if (IsSelected(i + 1, pageMode, rangeText)) sel.Add(i);
        if (sel.Count == 0) sel.Add(-1);
        return new BitmapPrintSource(provider, null, sel.ToArray(), srcWidths, srcHeights,
            scale, pageSize, monochrome, srcWidths.Length);
    }

    public static BitmapPrintSource CreateForPrint(BitmapSource[] bitmaps, int[] sourceIndices,
        double[] srcWidths, double[] srcHeights, double scale, Size pageSize, bool monochrome)
    {
        return new BitmapPrintSource(null, bitmaps, sourceIndices, srcWidths, srcHeights,
            scale, pageSize, monochrome, sourceIndices.Length);
    }

    public int[] SelectedIndices { get { return (int[])_indices.Clone(); } }

    public FixedDocument ToFixedDocument()
    {
        var fd = new FixedDocument();
        fd.DocumentPaginator.PageSize = _pageSize;
        for (int i = 0; i < _indices.Length; i++)
        {
            int displayIndex = i;
            var page = new FixedPage();
            page.Width = _pageSize.Width;
            page.Height = _pageSize.Height;
            page.Background = Brushes.White;
            page.Loaded += delegate(object sender, RoutedEventArgs e)
            {
                EnsurePreviewVisual((FixedPage)sender, displayIndex);
            };
            page.IsVisibleChanged += delegate(object sender, DependencyPropertyChangedEventArgs e)
            {
                EnsurePreviewVisual((FixedPage)sender, displayIndex);
            };
            fd.Pages.Add(new PageContent { Child = page });
        }
        return fd;
    }

    private void EnsurePreviewVisual(FixedPage page, int displayIndex)
    {
        if (!page.IsVisible || page.Children.Count > 0) return;
        DrawingVisual visual;
        try { visual = BuildVisual(displayIndex, false); }
        catch (Exception ex) { visual = BuildErrorVisual(ex); }
        page.Children.Add(new VisualHost(visual, _pageSize));
    }

    private BitmapSource GetBitmap(int displayIndex, bool highQuality)
    {
        if (_preloaded != null) return _preloaded[displayIndex];
        int src = _indices[displayIndex];
        if (src < 0) return null;
        return _provider(src, highQuality);
    }

    private DrawingVisual BuildErrorVisual(Exception ex)
    {
        var visual = new DrawingVisual();
        using (DrawingContext dc = visual.RenderOpen())
        {
            dc.DrawRectangle(Brushes.White, null, new Rect(0, 0, _pageSize.Width, _pageSize.Height));
            string msg = RenderErrorPrefix + ex.Message;
            var ft = new FormattedText(msg, CultureInfo.CurrentCulture, FlowDirection.LeftToRight,
                new Typeface("Microsoft YaHei UI"), 14.0, Brushes.Black, 1.0);
            ft.MaxTextWidth = Math.Max(50.0, _pageSize.Width - 144.0);
            dc.DrawText(ft, new Point(72.0, 72.0));
        }
        return visual;
    }

    private DrawingVisual BuildVisual(int displayIndex, bool highQuality)
    {
        int src = _indices[displayIndex];
        BitmapSource bmp = GetBitmap(displayIndex, highQuality);
        var visual = new DrawingVisual();
        using (DrawingContext dc = visual.RenderOpen())
        {
            double aw = _pageSize.Width, ah = _pageSize.Height;
            dc.DrawRectangle(Brushes.White, null, new Rect(0, 0, aw, ah));
            if (bmp == null || src < 0) return visual;

            BitmapSource drawBmp = _monochrome ? ToGrayscale(bmp) : bmp;
            double sw = _srcW[src], sh = _srcH[src];
            if (sw <= 0 || sh <= 0) { sw = drawBmp.PixelWidth; sh = drawBmp.PixelHeight; }

            bool rotate = (sw > sh) != (aw > ah);
            double lw = rotate ? sh : sw;
            double lh = rotate ? sw : sh;
            double fit = Math.Min(aw / lw, ah / lh);
            if (fit > 1.0) fit = 1.0;
            double total = fit * _scale;
            double w = sw * total, h = sh * total;

            dc.PushClip(new RectangleGeometry(new Rect(0, 0, aw, ah)));
            if (rotate)
            {
                double cx = aw / 2.0, cy = ah / 2.0;
                dc.PushTransform(new TranslateTransform(cx, cy));
                dc.PushTransform(new RotateTransform(90.0));
                dc.PushTransform(new TranslateTransform(-w / 2.0, -h / 2.0));
                dc.DrawImage(drawBmp, new Rect(0, 0, w, h));
                dc.Pop();
                dc.Pop();
                dc.Pop();
            }
            else
            {
                dc.DrawImage(drawBmp, new Rect((aw - w) / 2.0, (ah - h) / 2.0, w, h));
            }
            dc.Pop();
        }
        return visual;
    }

    private static BitmapSource ToGrayscale(BitmapSource src)
    {
        BitmapSource bgra = src;
        if (bgra.Format != PixelFormats.Bgra32)
            bgra = new FormatConvertedBitmap(bgra, PixelFormats.Bgra32, null, 0);
        int w = bgra.PixelWidth, h = bgra.PixelHeight;
        int stride = w * 4;
        byte[] px = new byte[stride * h];
        bgra.CopyPixels(px, stride, 0);
        for (int i = 0; i < px.Length; i += 4)
        {
            int b = px[i], g = px[i + 1], r = px[i + 2], a = px[i + 3];
            int lum = (r * 77 + g * 150 + b * 29) >> 8;
            int v = a >= 255 ? lum : (lum * a + 255 * (255 - a)) / 255;
            px[i] = (byte)v; px[i + 1] = (byte)v; px[i + 2] = (byte)v; px[i + 3] = 255;
        }
        var res = BitmapSource.Create(w, h, bgra.DpiX, bgra.DpiY, PixelFormats.Bgra32, null, px, stride);
        res.Freeze();
        return res;
    }

    private static bool InSpec(int page, string spec)
    {
        if (String.IsNullOrWhiteSpace(spec)) return true;
        foreach (string chunk in spec.Split(new char[] { ',', '\uFF0C', '\u3001', ' ' },
            StringSplitOptions.RemoveEmptyEntries))
        {
            string part = chunk.Trim();
            Match single = Regex.Match(part, @"^(\d+)$");
            if (single.Success)
            {
                if (Int32.Parse(single.Groups[1].Value, CultureInfo.InvariantCulture) == page) return true;
                continue;
            }
            Match range = Regex.Match(part, @"^(\d+)\s*-\s*(\d+)$");
            if (range.Success)
            {
                int a = Int32.Parse(range.Groups[1].Value, CultureInfo.InvariantCulture);
                int b = Int32.Parse(range.Groups[2].Value, CultureInfo.InvariantCulture);
                if (page >= Math.Min(a, b) && page <= Math.Max(a, b)) return true;
            }
        }
        return false;
    }

    private static bool IsSelected(int page, string mode, string rangeText)
    {
        switch (mode)
        {
            case "odd": return (page % 2 == 1);
            case "even": return (page % 2 == 0);
            case "custom": return InSpec(page, rangeText);
            default: return true;
        }
    }

    public override bool IsPageCountValid { get { return true; } }
    public override int PageCount { get { return _indices.Length; } }
    public override Size PageSize { get { return _pageSize; } set { } }
    public override IDocumentPaginatorSource Source { get { return this; } }

    public override DocumentPage GetPage(int pageNumber)
    {
        if (pageNumber < 0 || pageNumber >= _indices.Length) return DocumentPage.Missing;
        DrawingVisual visual;
        try { visual = BuildVisual(pageNumber, true); }
        catch (Exception ex) { visual = BuildErrorVisual(ex); }
        return new DocumentPage(visual, _pageSize, new Rect(_pageSize), new Rect(_pageSize));
    }
}

public static class ImageOps
{
    public static BitmapSource ApplyOrientation(BitmapSource src, int orientation)
    {
        if (src == null || orientation <= 1 || orientation > 8) return src;
        var g = new TransformGroup();
        switch (orientation)
        {
            case 2: g.Children.Add(new ScaleTransform(-1, 1)); break;
            case 3: g.Children.Add(new RotateTransform(180)); break;
            case 4: g.Children.Add(new ScaleTransform(1, -1)); break;
            case 5:
                g.Children.Add(new RotateTransform(90));
                g.Children.Add(new ScaleTransform(-1, 1));
                break;
            case 6: g.Children.Add(new RotateTransform(90)); break;
            case 7:
                g.Children.Add(new RotateTransform(270));
                g.Children.Add(new ScaleTransform(-1, 1));
                break;
            case 8: g.Children.Add(new RotateTransform(270)); break;
        }
        var tb = new TransformedBitmap(src, g);
        tb.Freeze();
        return tb;
    }
}

public static class NativeDpi
{
    [System.Runtime.InteropServices.DllImport("user32.dll")]
    private static extern uint GetDpiForSystem();

    public static double GetScale()
    {
        try
        {
            uint d = GetDpiForSystem();
            if (d >= 48 && d <= 960) return d / 96.0;
        }
        catch { }
        return 1.0;
    }
}
'@
Add-Type -TypeDefinition $csharp -ReferencedAssemblies @(
    'PresentationCore', 'PresentationFramework', 'WindowsBase', 'ReachFramework', 'System.Printing', 'System.Xaml'
)
[BitmapPrintSource]::RenderErrorPrefix = $script:S.RenderErrorPrefix

# ---------- 辅助函数：异常解包 / 致命错误 / 加密 PDF 密码框 ----------
function Get-ErrorChain {
    param($Exception)
    $list = New-Object System.Collections.Generic.List[System.Exception]
    $stack = New-Object System.Collections.Stack
    if ($Exception) { $stack.Push($Exception) }
    while ($stack.Count -gt 0) {
        $e = $stack.Pop()
        if ($e -is [System.AggregateException]) {
            foreach ($ie in $e.InnerExceptions) { $stack.Push($ie) }
        } else {
            [void]$list.Add($e)
            if ($e.InnerException) { $stack.Push($e.InnerException) }
        }
    }
    return $list
}

function Test-HResult {
    param($Exception, [long[]]$Codes)
    foreach ($e in (Get-ErrorChain $Exception)) {
        $hr = ([long]$e.HResult) -band 0xFFFFFFFFL
        foreach ($c in $Codes) { if ($hr -eq $c) { return $true } }
    }
    return $false
}

function Show-FatalError {
    param([string]$Message)
    [Console]::Error.WriteLine($Message)
    [void][System.Windows.MessageBox]::Show($Message, $script:S.AppTitle)
    exit 1
}

function Read-PdfPassword {
    param([string]$FileName)
    $script:pwdResult = $null
    $w = New-Object System.Windows.Window
    $w.Title = $script:S.PasswordTitle
    $w.Language = [System.Windows.Markup.XmlLanguage]::GetLanguage($uiChoice)
    $w.Width = 380
    $w.Height = 190
    $w.ResizeMode = [System.Windows.ResizeMode]::NoResize
    $w.WindowStartupLocation = [System.Windows.WindowStartupLocation]::CenterScreen
    $w.Background = New-Object System.Windows.Media.SolidColorBrush([System.Windows.Media.Color]::FromRgb(32, 33, 36))
    $w.Foreground = New-Object System.Windows.Media.SolidColorBrush([System.Windows.Media.Color]::FromRgb(232, 234, 237))
    $w.FontFamily = New-Object System.Windows.Media.FontFamily('Microsoft YaHei UI')
    $w.FontSize = 12.0
    $sp = New-Object System.Windows.Controls.StackPanel
    $sp.Margin = [System.Windows.Thickness]::new(20)
    $t1 = New-Object System.Windows.Controls.TextBlock
    $t1.Text = $script:S.PasswordPrompt
    $t1.Foreground = $w.Foreground
    $t1.TextWrapping = [System.Windows.TextWrapping]::Wrap
    [void]$sp.Children.Add($t1)
    $t2 = New-Object System.Windows.Controls.TextBlock
    $t2.Text = [IO.Path]::GetFileName($FileName)
    $t2.Foreground = New-Object System.Windows.Media.SolidColorBrush([System.Windows.Media.Color]::FromRgb(154, 160, 166))
    $t2.Margin = [System.Windows.Thickness]::new(0, 4, 0, 8)
    $t2.TextTrimming = [System.Windows.TextTrimming]::CharacterEllipsis
    [void]$sp.Children.Add($t2)
    $pb = New-Object System.Windows.Controls.PasswordBox
    $pb.Height = 30
    $pb.Background = New-Object System.Windows.Media.SolidColorBrush([System.Windows.Media.Color]::FromRgb(48, 49, 52))
    $pb.Foreground = $w.Foreground
    $pb.CaretBrush = $w.Foreground
    $pb.BorderBrush = New-Object System.Windows.Media.SolidColorBrush([System.Windows.Media.Color]::FromRgb(85, 87, 94))
    $pb.BorderThickness = [System.Windows.Thickness]::new(1)
    $pb.Padding = [System.Windows.Thickness]::new(6, 4, 6, 4)
    [void]$sp.Children.Add($pb)
    $row = New-Object System.Windows.Controls.StackPanel
    $row.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $row.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Right
    $row.Margin = [System.Windows.Thickness]::new(0, 14, 0, 0)
    $cancel = New-Object System.Windows.Controls.Button
    $cancel.Content = $script:S.Cancel
    $cancel.Width = 80
    $cancel.Height = 30
    $cancel.Background = New-Object System.Windows.Media.SolidColorBrush([System.Windows.Media.Color]::FromRgb(60, 64, 67))
    $cancel.Foreground = $w.Foreground
    $cancel.BorderThickness = [System.Windows.Thickness]::new(0)
    $cancel.add_Click({ $script:pwdResult = $null; $w.Close() })
    $ok = New-Object System.Windows.Controls.Button
    $ok.Content = $script:S.Ok
    $ok.Width = 80
    $ok.Height = 30
    $ok.Margin = [System.Windows.Thickness]::new(8, 0, 0, 0)
    $ok.Background = New-Object System.Windows.Media.SolidColorBrush([System.Windows.Media.Color]::FromRgb(138, 180, 248))
    $ok.Foreground = New-Object System.Windows.Media.SolidColorBrush([System.Windows.Media.Color]::FromRgb(32, 33, 36))
    $ok.BorderThickness = [System.Windows.Thickness]::new(0)
    $ok.IsDefault = $true
    $ok.add_Click({ $script:pwdResult = $pb.Password; $w.Close() })
    [void]$row.Children.Add($cancel)
    [void]$row.Children.Add($ok)
    [void]$sp.Children.Add($row)
    $w.Content = $sp
    $w.add_Loaded({ [void]$pb.Focus() })
    $w.ShowDialog() | Out-Null
    if ($null -eq $script:pwdResult) { return $null }
    return [string]$script:pwdResult
}

# ---------- PDF（Windows.Data.Pdf）与图片（WIC）支持 ----------
function Initialize-WinRT {
    if ($script:winrtReady) { return }
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $script:asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and $_.IsGenericMethod -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
    })[0]
    $script:asTaskAction = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
        $_.Name -eq 'AsTask' -and -not $_.IsGenericMethod -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction'
    })[0]
    $script:sfType = [Windows.Storage.StorageFile, Windows.Storage, ContentType=WindowsRuntime]
    $script:pdfDocType = [Windows.Data.Pdf.PdfDocument, Windows.Data.Pdf, ContentType=WindowsRuntime]
    $script:winrtReady = $true
}

function Wait-WinRTOperation {
    param($Operation, [Type]$ResultType, [int]$TimeoutMs = 60000)
    $task = $script:asTaskGeneric.MakeGenericMethod($ResultType).Invoke($null, @($Operation))
    if (-not $task.Wait($TimeoutMs)) { throw [System.TimeoutException]::new($script:S.OperationTimeout) }
    return $task.Result
}

function Wait-WinRTAction {
    param($Operation, [int]$TimeoutMs = 120000)
    $task = $script:asTaskAction.Invoke($null, @($Operation))
    if (-not $task.Wait($TimeoutMs)) { throw [System.TimeoutException]::new($script:S.OperationTimeout) }
}

function Open-PdfDocument {
    param([string]$Path, [string]$Password = '')
    Initialize-WinRT
    $sfType = $script:sfType
    $pdfType = $script:pdfDocType
    $sf = Wait-WinRTOperation -Operation ($sfType::GetFileFromPathAsync($Path)) -ResultType $sfType
    $op = if ($Password) { $pdfType::LoadFromFileAsync($sf, $Password) } else { $pdfType::LoadFromFileAsync($sf) }
    return (Wait-WinRTOperation -Operation $op -ResultType $pdfType)
}

function Read-PdfInfo {
    param([string]$Path)
    $doc = $null
    $password = ''
    $attempts = 0
    while ($true) {
        try {
            $doc = Open-PdfDocument -Path $Path -Password $password
            break
        } catch {
            $ex = $_.Exception
            if (Test-HResult -Exception $ex -Codes @(0x8007052BL)) {
                $attempts++
                if ($attempts -gt 3) { Show-FatalError $script:S.TooManyPasswordAttempts }
                if ($attempts -gt 1) { [void][System.Windows.MessageBox]::Show($script:S.WrongPassword, $script:S.AppTitle) }
                $password = Read-PdfPassword -FileName $Path
                if ($null -eq $password) { exit 0 }
                continue
            }
            if (Test-HResult -Exception $ex -Codes @(0x80070002L)) { Show-FatalError ($script:S.FileNotFound -f $Path) }
            if (Test-HResult -Exception $ex -Codes @(0x80004005L, 0x80048014L)) {
                Show-FatalError $script:S.PdfOpenInvalid
            }
            $inner = Get-ErrorChain $ex
            $msg = if ($inner.Count -gt 0) { $inner[$inner.Count - 1].Message } else { $ex.Message }
            Show-FatalError ($script:S.PdfOpenFailed -f $msg)
        }
    }
    $n = [int]$doc.PageCount
    if ($n -le 0) { Show-FatalError $script:S.PdfNoPages }
    $widths = [double[]]::new($n)
    $heights = [double[]]::new($n)
    for ($i = 0; $i -lt $n; $i++) {
        $p = $doc.GetPage($i)
        try {
            $widths[$i] = [double]$p.Size.Width
            $heights[$i] = [double]$p.Size.Height
        } finally {
            try { $p.Dispose() } catch { }
        }
    }
    return [pscustomobject]@{ Document = $doc; PageCount = $n; Widths = $widths; Heights = $heights }
}

function Render-PdfPage {
    param([int]$Index, [double]$TargetDpi)
    try {
        $page = $script:pdfDoc.GetPage($Index)
    } catch {
        $inner = Get-ErrorChain $_.Exception
        $msg = if ($inner.Count -gt 0) { $inner[$inner.Count - 1].Message } else { $_.Exception.Message }
        throw [System.InvalidOperationException]::new(($script:S.PdfPageRenderFailed -f ($Index + 1), $msg))
    }
    try {
        $w = [double]$script:srcWidths[$Index]
        $dest = $w * $TargetDpi / $script:systemDpi
        if ($dest -lt 1.0) { $dest = 1.0 }
        $mem = New-Object Windows.Storage.Streams.InMemoryRandomAccessStream
        try {
            $opt = New-Object Windows.Data.Pdf.PdfPageRenderOptions
            $opt.DestinationWidth = $dest
            $opt.BackgroundColor = [Windows.UI.Color]::FromArgb(255, 255, 255, 255)
            Wait-WinRTAction -Operation ($page.RenderToStreamAsync($mem, $opt)) -TimeoutMs 120000
            $ns = [System.IO.WindowsRuntimeStreamExtensions]::AsStream($mem)
            try {
                $ns.Position = 0
                $frame = [System.Windows.Media.Imaging.BitmapFrame]::Create(
                    $ns,
                    [System.Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat,
                    [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
                if ($frame.CanFreeze -and -not $frame.IsFrozen) { $frame.Freeze() }
                return $frame
            } finally {
                try { $ns.Dispose() } catch { }
            }
        } finally {
            try { $mem.Dispose() } catch { }
        }
    } finally {
        try { $page.Dispose() } catch { }
    }
}

function Get-PdfPreviewBitmap {
    param([int]$Index)
    $cache = $script:pdfPreviewCache
    if ($cache.ContainsKey($Index)) { return $cache[$Index] }
    $bmp = Render-PdfPage -Index $Index -TargetDpi 96.0
    $cache[$Index] = $bmp
    $script:pdfPreviewOrder.Enqueue($Index)
    while ($cache.Count -gt 24) {
        $old = $script:pdfPreviewOrder.Dequeue()
        [void]$cache.Remove($old)
    }
    return $bmp
}

function Read-ImageInfo {
    param([string]$Path)
    try {
        $dec = [System.Windows.Media.Imaging.BitmapDecoder]::Create(
            [Uri]::new($Path),
            [System.Windows.Media.Imaging.BitmapCreateOptions]::PreservePixelFormat,
            [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
    } catch {
        $inner = Get-ErrorChain $_.Exception
        $msg = if ($inner.Count -gt 0) { $inner[$inner.Count - 1].Message } else { $_.Exception.Message }
        Show-FatalError ($script:S.ImageDecodeFailed -f $msg)
    }
    $frames = New-Object System.Collections.Generic.List[System.Windows.Media.Imaging.BitmapSource]
    $dw = New-Object System.Collections.Generic.List[double]
    $dh = New-Object System.Collections.Generic.List[double]
    foreach ($fr in $dec.Frames) {
        $orient = 1
        try {
            $md = $fr.Metadata
            if ($md -is [System.Windows.Media.Imaging.BitmapMetadata]) {
                $q = $md.GetQuery('System.Photo.Orientation')
                if ($null -ne $q) { $orient = [int]$q }
            }
        } catch { $orient = 1 }
        $bmp = $null
        try { $bmp = [ImageOps]::ApplyOrientation($fr, $orient) } catch { $bmp = $fr }
        try { if ($bmp.CanFreeze -and -not $bmp.IsFrozen) { $bmp.Freeze() } } catch { }
        $dpiX = if ($bmp.DpiX -gt 0) { [double]$bmp.DpiX } else { 96.0 }
        $dpiY = if ($bmp.DpiY -gt 0) { [double]$bmp.DpiY } else { 96.0 }
        $frames.Add($bmp)
        $dw.Add([double]$bmp.PixelWidth * 96.0 / $dpiX)
        $dh.Add([double]$bmp.PixelHeight * 96.0 / $dpiY)
    }
    if ($frames.Count -eq 0) { Show-FatalError $script:S.ImageNoFrames }
    return [pscustomobject]@{ Frames = $frames.ToArray(); PageCount = $frames.Count; Widths = $dw.ToArray(); Heights = $dh.ToArray() }
}

# 识别文本文件编码：先看 BOM，再按严格 UTF-8、GB18030、系统 ANSI 代码页的顺序回退
function Test-TextFileHeader {
    param([byte[]]$Bytes, [int]$Count)
    if ($Count -ge 4 -and (($Bytes[0] -eq 0xFF -and $Bytes[1] -eq 0xFE -and $Bytes[2] -eq 0x00 -and $Bytes[3] -eq 0x00) -or
        ($Bytes[0] -eq 0x00 -and $Bytes[1] -eq 0x00 -and $Bytes[2] -eq 0xFE -and $Bytes[3] -eq 0xFF))) { return $true }
    if ($Count -ge 3 -and $Bytes[0] -eq 0xEF -and $Bytes[1] -eq 0xBB -and $Bytes[2] -eq 0xBF) { return $true }
    if ($Count -ge 2 -and (($Bytes[0] -eq 0xFF -and $Bytes[1] -eq 0xFE) -or ($Bytes[0] -eq 0xFE -and $Bytes[1] -eq 0xFF))) { return $true }
    return $false
}

function Test-Utf16WithoutBom {
    param([byte[]]$Bytes, [int]$Count)
    if ($Count -lt 8) { return $false }
    $pairs = [int][Math]::Floor([Math]::Min($Count, 512) / 2)
    if ($pairs -lt 4) { return $false }
    $nulEven = 0
    $nulOdd = 0
    $printableEven = 0
    $printableOdd = 0
    for ($i = 0; $i -lt $pairs; $i++) {
        $a = [int]$Bytes[$i * 2]
        $b = [int]$Bytes[$i * 2 + 1]
        if ($a -eq 0) { $nulEven++ } elseif ($a -ge 0x20 -or $a -eq 9 -or $a -eq 10 -or $a -eq 13) { $printableEven++ }
        if ($b -eq 0) { $nulOdd++ } elseif ($b -ge 0x20 -or $b -eq 9 -or $b -eq 10 -or $b -eq 13) { $printableOdd++ }
    }
    $le = ($nulOdd * 20 -gt $pairs * 12 -and $nulEven * 20 -lt $pairs -and ($printableEven * 10) -ge (($pairs - $nulEven) * 9))
    $be = ($nulEven * 20 -gt $pairs * 12 -and $nulOdd * 20 -lt $pairs -and ($printableOdd * 10) -ge (($pairs - $nulOdd) * 9))
    return ($le -or $be)
}

function Read-TextFileLines {
    param([string]$Path)
    $bytes = [IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -eq 0) { return }
    $offset = 0
    $enc = $null
    if (4 -le $bytes.Length -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE -and $bytes[2] -eq 0x00 -and $bytes[3] -eq 0x00) {
        $enc = New-Object System.Text.UTF32Encoding($false, $false); $offset = 4
    } elseif (4 -le $bytes.Length -and $bytes[0] -eq 0x00 -and $bytes[1] -eq 0x00 -and $bytes[2] -eq 0xFE -and $bytes[3] -eq 0xFF) {
        $enc = New-Object System.Text.UTF32Encoding($true, $false); $offset = 4
    } elseif (3 -le $bytes.Length -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
        $enc = New-Object System.Text.UTF8Encoding($false); $offset = 3
    } elseif (2 -le $bytes.Length -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        $enc = New-Object System.Text.UnicodeEncoding($false, $false); $offset = 2
    } elseif (2 -le $bytes.Length -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) {
        $enc = New-Object System.Text.UnicodeEncoding($true, $false); $offset = 2
    }
    $text = $null
    if ($enc) {
        $text = $enc.GetString($bytes, $offset, $bytes.Length - $offset)
    } elseif (Test-Utf16WithoutBom -Bytes $bytes -Count $bytes.Length) {
        # 无 BOM 的 UTF-16：按奇偶字节位置的 NUL 数量判断字节序
        $be = $false
        $probe = [Math]::Min($bytes.Length, 512)
        $nulEven = 0
        $nulOdd = 0
        for ($i = 0; $i -lt $probe; $i++) {
            if ($bytes[$i] -eq 0) {
                if (($i % 2) -eq 0) { $nulEven++ } else { $nulOdd++ }
            }
        }
        if ($nulEven -gt $nulOdd) { $be = $true }
        $enc = New-Object System.Text.UnicodeEncoding($be, $false)
        $text = $enc.GetString($bytes)
    } else {
        try {
            $text = (New-Object System.Text.UTF8Encoding($false, $true)).GetString($bytes)
        } catch {
            try {
                $gb = [System.Text.Encoding]::GetEncoding(54936, [System.Text.EncoderFallback]::ExceptionFallback, [System.Text.DecoderFallback]::ExceptionFallback)
                $text = $gb.GetString($bytes)
            } catch {
                $text = [System.Text.Encoding]::Default.GetString($bytes)
            }
        }
    }
    $text = $text.Replace("`r`n", "`n").Replace("`r", "`n")
    $lines = $text.Split("`n")
    if ($text.EndsWith("`n") -and $lines.Length -gt 1) {
        $lines = $lines[0..($lines.Length - 2)]
    }
    return $lines
}

function Get-FileKind {
    param([string]$Path)
    $ext = [IO.Path]::GetExtension($Path).ToLowerInvariant()
    if ($ext -eq '.pdf') { return 'pdf' }
    $imgExt = @('.png', '.jpg', '.jpeg', '.jfif', '.jpe', '.bmp', '.gif', '.tif', '.tiff', '.ico',
        '.webp', '.heic', '.heif', '.avif', '.wdp', '.jxr')
    if ($imgExt -contains $ext) { return 'image' }
    $buf = $null
    $n = 0
    $fs = $null
    try {
        $fs = [IO.File]::OpenRead($Path)
        $buf = New-Object byte[] 8192
        $n = $fs.Read($buf, 0, $buf.Length)
    } catch {
        return 'text'
    } finally {
        if ($fs) { $fs.Close() }
    }
    if ($n -ge 4) {
        $headText = [Text.Encoding]::ASCII.GetString($buf, 0, $n)
        $headCut = $headText.Substring(0, [Math]::Min(1024, $headText.Length))
        if ($headCut.Contains('%PDF-')) { return 'pdf' }
        if (($buf[0] -eq 0x89 -and $buf[1] -eq 0x50 -and $buf[2] -eq 0x4E -and $buf[3] -eq 0x47) -or
            ($buf[0] -eq 0xFF -and $buf[1] -eq 0xD8) -or
            ($buf[0] -eq 0x47 -and $buf[1] -eq 0x49 -and $buf[2] -eq 0x46) -or
            ($buf[0] -eq 0x42 -and $buf[1] -eq 0x4D) -or
            ($buf[0] -eq 0x49 -and $buf[1] -eq 0x49 -and $buf[2] -eq 0x2A -and $buf[3] -eq 0x00) -or
            ($buf[0] -eq 0x4D -and $buf[1] -eq 0x4D -and $buf[2] -eq 0x00 -and $buf[3] -eq 0x2A)) { return 'image' }
        if ($n -ge 12 -and [Text.Encoding]::ASCII.GetString($buf, 0, 4) -eq 'RIFF' -and
            [Text.Encoding]::ASCII.GetString($buf, 8, 4) -eq 'WEBP') { return 'image' }
        if (Test-TextFileHeader -Bytes $buf -Count $n) { return 'text' }
        if (Test-Utf16WithoutBom -Bytes $buf -Count $n) { return 'text' }
        $check = [Math]::Min($n, 4096)
        for ($i = 0; $i -lt $check; $i++) { if ($buf[$i] -eq 0) { return 'binary' } }
    }
    return 'text'
}

$script:sourceKind = 'text'
$script:srcWidths = $null
$script:srcHeights = $null
$script:pageProvider = $null
$script:imageFrames = $null
$script:pdfDoc = $null
$script:pdfPreviewCache = $null
$script:pdfPreviewOrder = $null
$script:pdfRenderDpi = 200.0
$script:systemDpi = 96.0

# ---------- 读取源内容（文本 / PDF / 图片） ----------
if ($Source -eq 'selection') {
    $c = (New-Object IO.StreamReader([Console]::OpenStandardInput(), [Text.Encoding]::UTF8)).ReadToEnd()
    if ([string]::IsNullOrWhiteSpace($c)) {
        [Console]::Error.WriteLine($script:S.NoSelectedText)
        exit 1
    }
    $script:lines = ($c -split "`r?`n")
    $docName = $script:S.SelectionDocumentName
} else {
    $f = [string]$env:PLUGIN_FILE
    if (-not $f -or -not (Test-Path -LiteralPath $f -PathType Leaf)) {
        [Console]::Error.WriteLine($script:S.NoPrintableFile)
        exit 1
    }
    $r = (Resolve-Path -LiteralPath $f).ProviderPath
    $docName = [IO.Path]::GetFileName($r)
    $kind = Get-FileKind -Path $r
    if ($kind -eq 'pdf') {
        $script:sourceKind = 'pdf'
        $info = Read-PdfInfo -Path $r
        $script:pdfDoc = $info.Document
        $script:srcWidths = $info.Widths
        $script:srcHeights = $info.Heights
        $script:systemDpi = 96.0 * [NativeDpi]::GetScale()
        $script:pdfPreviewCache = New-Object 'System.Collections.Generic.Dictionary[int,System.Windows.Media.Imaging.BitmapSource]'
        $script:pdfPreviewOrder = New-Object 'System.Collections.Generic.Queue[int]'
    } elseif ($kind -eq 'image') {
        $script:sourceKind = 'image'
        $info = Read-ImageInfo -Path $r
        $script:imageFrames = $info.Frames
        $script:srcWidths = $info.Widths
        $script:srcHeights = $info.Heights
    } elseif ($kind -eq 'binary') {
        Show-FatalError ($script:S.UnsupportedFile -f $r)
    } else {
        $script:lines = @(Read-TextFileLines -Path $r)
    }
}

$script:pageProvider = [Func[int, bool, System.Windows.Media.Imaging.BitmapSource]]{
    param([int]$index, [bool]$highQuality)
    if ($script:sourceKind -eq 'pdf') {
        if ($highQuality) { return (Render-PdfPage -Index $index -TargetDpi $script:pdfRenderDpi) }
        return (Get-PdfPreviewBitmap -Index $index)
    }
    return $script:imageFrames[$index]
}

$server = New-Object System.Printing.LocalPrintServer
$queues = @($server.GetPrintQueues())
if ($queues.Count -eq 0) {
    [Console]::Error.WriteLine($script:S.NoPrinterFound)
    exit 1
}
$defaultName = $null
try { $defaultName = [string]$server.DefaultPrintQueue.Name } catch { }
$defaultQueue = $queues | Where-Object { $_.Name -eq $defaultName } | Select-Object -First 1
if (-not $defaultQueue) { $defaultQueue = $queues[0] }

function New-PrintSource {
    param(
        [string]$QueueName,
        [double]$Scale,
        [bool]$Landscape,
        [bool]$Monochrome,
        [string]$PageMode,
        [string]$RangeText
    )
    $ticket = $null
    $q = $queues | Where-Object { $_.Name -eq $QueueName } | Select-Object -First 1
    if ($q) { $ticket = $q.DefaultPrintTicket }
    if ($ticket -and $ticket.PageMediaSize) {
        $w = [double]$ticket.PageMediaSize.Width
        $h = [double]$ticket.PageMediaSize.Height
        if ($w -le 0) { $w = 793.700787401575 }
        if ($h -le 0) { $h = 1122.51968503937 }
    } else {
        $w = 793.700787401575; $h = 1122.51968503937
    }
    if ($Landscape -and $h -gt $w) {
        $tmp = $w; $w = $h; $h = $tmp
    } elseif (-not $Landscape -and $w -gt $h) {
        $tmp = $w; $w = $h; $h = $tmp
    }
    $size = New-Object System.Windows.Size($w, $h)
    if ($script:sourceKind -ne 'text') {
        return [BitmapPrintSource]::CreatePreview(
            $script:pageProvider,
            [double[]]$script:srcWidths,
            [double[]]$script:srcHeights,
            [double]$Scale,
            $size,
            [bool]$Monochrome,
            [string]$PageMode,
            [string]$RangeText
        )
    }
    return [TextPrintSource]::new(
        [string[]]$script:lines,
        [double]$Scale,
        $size,
        [double]96.0, [double]96.0, [double]96.0, [double]96.0,
        [double]12.0, 'Consolas', [bool]$Monochrome,
        [string]$PageMode, [string]$RangeText
    )
}

# ---------- WPF 打印预览界面（所有打印方式统一入口） ----------
$bg = [System.Windows.Media.Color]::FromRgb(32, 33, 36)
$panelBg = [System.Windows.Media.Color]::FromRgb(38, 39, 43)
$inputBg = [System.Windows.Media.Color]::FromRgb(48, 49, 52)
$border = [System.Windows.Media.Color]::FromRgb(85, 87, 94)
$fg = [System.Windows.Media.Color]::FromRgb(232, 234, 237)
$muted = [System.Windows.Media.Color]::FromRgb(154, 160, 166)
$accent = [System.Windows.Media.Color]::FromRgb(138, 180, 248)

$window = New-Object System.Windows.Window
$window.Title = $script:S.AppTitle
$window.Language = [System.Windows.Markup.XmlLanguage]::GetLanguage($uiChoice)
$window.WindowStartupLocation = [System.Windows.WindowStartupLocation]::CenterScreen
$window.WindowState = [System.Windows.WindowState]::Maximized
$window.Background = New-Object System.Windows.Media.SolidColorBrush($bg)
$window.Foreground = New-Object System.Windows.Media.SolidColorBrush($fg)
$window.FontFamily = New-Object System.Windows.Media.FontFamily('Microsoft YaHei UI')
$window.FontSize = 12.0

$grid = New-Object System.Windows.Controls.Grid
$colLeft = New-Object System.Windows.Controls.ColumnDefinition
$colLeft.Width = [System.Windows.GridLength]::new(340.0)
$colRight = New-Object System.Windows.Controls.ColumnDefinition
$colRight.Width = [System.Windows.GridLength]::new(1.0, [System.Windows.GridUnitType]::Star)
[void]$grid.ColumnDefinitions.Add($colLeft)
[void]$grid.ColumnDefinitions.Add($colRight)

$viewer = New-Object System.Windows.Controls.DocumentViewer
$viewer.Background = New-Object System.Windows.Media.SolidColorBrush([System.Windows.Media.Color]::FromRgb(245, 246, 247))
$viewer.Foreground = New-Object System.Windows.Media.SolidColorBrush($fg)
[System.Windows.Controls.Grid]::SetColumn($viewer, 1)
[void]$grid.Children.Add($viewer)

# 隐藏 DocumentViewer 默认的查找文本栏，并屏蔽 Ctrl+F 查找
$findBinding = New-Object System.Windows.Input.CommandBinding([System.Windows.Input.ApplicationCommands]::Find, { param($s, $e) $e.Handled = $true })
[void]$viewer.CommandBindings.Add($findBinding)
$viewer.add_PreviewKeyDown({
    param($s, $e)
    if ($e.Key -eq [System.Windows.Input.Key]::F -and ([System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control)) {
        $e.Handled = $true
    }
})
$viewer.add_Loaded({
    $findHost = $viewer.Template.FindName('PART_FindToolBarHost', $viewer)
    if ($findHost) { $findHost.Visibility = [System.Windows.Visibility]::Collapsed }
})

$leftDock = New-Object System.Windows.Controls.DockPanel
[System.Windows.Controls.Grid]::SetColumn($leftDock, 0)
$leftDock.Background = New-Object System.Windows.Media.SolidColorBrush($panelBg)
[void]$grid.Children.Add($leftDock)

function New-TextBrush { param([System.Windows.Media.Color]$Color) return (New-Object System.Windows.Media.SolidColorBrush($Color)) }
$fgBrush = New-TextBrush $fg
$mutedBrush = New-TextBrush $muted
$inputBrush = New-TextBrush $inputBg
$borderBrush = New-TextBrush $border
$accentBrush = New-TextBrush $accent

function New-SectionTitle {
    param([string]$Text)
    $l = New-Object System.Windows.Controls.TextBlock
    $l.Text = $Text
    $l.Foreground = $fgBrush
    $l.FontWeight = [System.Windows.FontWeights]::SemiBold
    $l.Margin = [System.Windows.Thickness]::new(0, 14, 0, 6)
    return $l
}

function New-Hint {
    param([string]$Text)
    $l = New-Object System.Windows.Controls.TextBlock
    $l.Text = $Text
    $l.Foreground = $mutedBrush
    $l.FontSize = 10.5
    $l.TextWrapping = [System.Windows.TextWrapping]::Wrap
    $l.Margin = [System.Windows.Thickness]::new(0, 0, 0, 6)
    return $l
}

function New-FlatBox {
    param([string]$Text = '')
    $t = New-Object System.Windows.Controls.TextBox
    $t.Text = $Text
    $t.Background = $inputBrush
    $t.Foreground = $fgBrush
    $t.CaretBrush = $fgBrush
    $t.BorderBrush = $borderBrush
    $t.BorderThickness = [System.Windows.Thickness]::new(1)
    $t.Padding = [System.Windows.Thickness]::new(6, 4, 6, 4)
    $t.Height = 30
    $t.Margin = [System.Windows.Thickness]::new(0, 0, 0, 4)
    return $t
}

$comboStyleXaml = @'
<Style xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" TargetType="{x:Type ComboBox}">
    <Setter Property="Background" Value="#303134"/>
    <Setter Property="Foreground" Value="#E8EAED"/>
    <Setter Property="BorderBrush" Value="#55575E"/>
    <Setter Property="BorderThickness" Value="1"/>
    <Setter Property="ItemContainerStyle">
        <Setter.Value>
            <Style TargetType="{x:Type ComboBoxItem}">
                <Setter Property="Foreground" Value="#E8EAED"/>
                <Setter Property="Background" Value="#303134"/>
                <Setter Property="Padding" Value="8,4"/>
            </Style>
        </Setter.Value>
    </Setter>
    <Setter Property="Template">
        <Setter.Value>
            <ControlTemplate TargetType="{x:Type ComboBox}">
                <Grid>
                    <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="3">
                        <Grid>
                            <ContentPresenter Margin="8,4,28,4" VerticalAlignment="Center"
                                Content="{TemplateBinding SelectionBoxItem}"
                                ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"/>
                            <ToggleButton Background="Transparent" BorderThickness="0"
                                HorizontalContentAlignment="Right" VerticalContentAlignment="Center"
                                IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
                                <Path Data="M0,0 L4,4 L8,0 Z" Fill="{TemplateBinding Foreground}" Margin="0,0,8,0"/>
                            </ToggleButton>
                        </Grid>
                    </Border>
                    <Popup IsOpen="{TemplateBinding IsDropDownOpen}" Placement="Bottom"
                        AllowsTransparency="True" Focusable="False" MinWidth="{TemplateBinding ActualWidth}">
                        <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1">
                            <ScrollViewer MaxHeight="240">
                                <ItemsPresenter/>
                            </ScrollViewer>
                        </Border>
                    </Popup>
                </Grid>
            </ControlTemplate>
        </Setter.Value>
    </Setter>
</Style>
'@
$comboStyle = [System.Windows.Markup.XamlReader]::Parse($comboStyleXaml)

function New-FlatCombo {
    $c = New-Object System.Windows.Controls.ComboBox
    $c.Style = $comboStyle
    $c.Background = $inputBrush
    $c.Foreground = $fgBrush
    $c.BorderBrush = $borderBrush
    $c.BorderThickness = [System.Windows.Thickness]::new(1)
    $c.Padding = [System.Windows.Thickness]::new(6, 4, 6, 4)
    $c.Height = 30
    $c.Margin = [System.Windows.Thickness]::new(0, 0, 0, 4)
    return $c
}

function New-FlatRadio {
    param([string]$Text)
    $r = New-Object System.Windows.Controls.RadioButton
    $r.Content = $Text
    $r.Foreground = $fgBrush
    $r.Margin = [System.Windows.Thickness]::new(0, 2, 0, 2)
    return $r
}

$btnBar = New-Object System.Windows.Controls.Border
$btnBar.Background = New-TextBrush $panelBg
$btnBar.Padding = [System.Windows.Thickness]::new(20, 12, 20, 12)
[System.Windows.Controls.DockPanel]::SetDock($btnBar, [System.Windows.Controls.Dock]::Bottom)
$btnRow = New-Object System.Windows.Controls.Grid
$c1 = New-Object System.Windows.Controls.ColumnDefinition
$c1.Width = [System.Windows.GridLength]::new(1.0, [System.Windows.GridUnitType]::Star)
$c2 = New-Object System.Windows.Controls.ColumnDefinition
$c2.Width = [System.Windows.GridLength]::new(1.0, [System.Windows.GridUnitType]::Star)
[void]$btnRow.ColumnDefinitions.Add($c1)
[void]$btnRow.ColumnDefinitions.Add($c2)

$btnCancel = New-Object System.Windows.Controls.Button
$btnCancel.Content = $script:S.Cancel
$btnCancel.Height = 36
$btnCancel.Margin = [System.Windows.Thickness]::new(0, 0, 6, 0)
$btnCancel.Background = New-TextBrush ([System.Windows.Media.Color]::FromRgb(60, 64, 67))
$btnCancel.Foreground = $fgBrush
$btnCancel.BorderThickness = [System.Windows.Thickness]::new(0)
$btnCancel.add_Click({ $window.Close() })
[System.Windows.Controls.Grid]::SetColumn($btnCancel, 0)
[void]$btnRow.Children.Add($btnCancel)

$btnPrint = New-Object System.Windows.Controls.Button
$btnPrint.Content = $script:S.AppTitle
$btnPrint.Height = 36
$btnPrint.Margin = [System.Windows.Thickness]::new(6, 0, 0, 0)
$btnPrint.Background = $accentBrush
$btnPrint.Foreground = New-TextBrush $bg
$btnPrint.BorderThickness = [System.Windows.Thickness]::new(0)
[System.Windows.Controls.Grid]::SetColumn($btnPrint, 1)
[void]$btnRow.Children.Add($btnPrint)
$btnBar.Child = $btnRow
[void]$leftDock.Children.Add($btnBar)

$scroll = New-Object System.Windows.Controls.ScrollViewer
$scroll.VerticalScrollBarVisibility = [System.Windows.Controls.ScrollBarVisibility]::Auto
$scroll.HorizontalScrollBarVisibility = [System.Windows.Controls.ScrollBarVisibility]::Disabled
$stack = New-Object System.Windows.Controls.StackPanel
$stack.Margin = [System.Windows.Thickness]::new(20, 16, 20, 16)
$scroll.Content = $stack
[void]$leftDock.Children.Add($scroll)

$titleBlock = New-Object System.Windows.Controls.TextBlock
$titleBlock.Text = $script:S.AppTitle
$titleBlock.Foreground = $fgBrush
$titleBlock.FontSize = 22
$titleBlock.FontWeight = [System.Windows.FontWeights]::SemiBold
[void]$stack.Children.Add($titleBlock)

$totalBlock = New-Object System.Windows.Controls.TextBlock
$totalBlock.Text = ($script:S.TotalPages -f 1)
$totalBlock.Foreground = $mutedBrush
$totalBlock.Margin = [System.Windows.Thickness]::new(0, 2, 0, 6)
[void]$stack.Children.Add($totalBlock)

[void]$stack.Children.Add((New-SectionTitle $script:S.Printer))
$printerCombo = New-FlatCombo
foreach ($q in $queues) { [void]$printerCombo.Items.Add($q.Name) }
[void]$stack.Children.Add($printerCombo)

[void]$stack.Children.Add((New-SectionTitle $script:S.Copies))
$copiesBox = New-FlatBox '1'
$copiesBox.Width = 120
$copiesBox.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Left
[void]$stack.Children.Add($copiesBox)

[void]$stack.Children.Add((New-SectionTitle $script:S.Layout))
$radioPortrait = New-FlatRadio $script:S.Portrait
$radioLandscape = New-FlatRadio $script:S.Landscape
$radioPortrait.IsChecked = $true
$layoutRow = New-Object System.Windows.Controls.StackPanel
$layoutRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
[void]$layoutRow.Children.Add($radioPortrait)
[void]$layoutRow.Children.Add($radioLandscape)
[void]$stack.Children.Add($layoutRow)

[void]$stack.Children.Add((New-SectionTitle $script:S.Pages))
$radioAll = New-FlatRadio $script:S.AllPages
$radioOdd = New-FlatRadio $script:S.OddPages
$radioEven = New-FlatRadio $script:S.EvenPages
$radioCustom = New-FlatRadio $script:S.CustomPages
$radioAll.IsChecked = $true
[void]$stack.Children.Add($radioAll)
[void]$stack.Children.Add($radioOdd)
[void]$stack.Children.Add($radioEven)
[void]$stack.Children.Add($radioCustom)
$rangeBox = New-FlatBox ''
$rangeBox.Width = 240
$rangeBox.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Left
$rangeBox.IsEnabled = $false
[void]$stack.Children.Add($rangeBox)
[void]$stack.Children.Add((New-Hint $script:S.RangeHint))

[void]$stack.Children.Add((New-SectionTitle $script:S.Color))
$colorCombo = New-FlatCombo
$colorCombo.Width = 130
$colorCombo.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Left
[void]$colorCombo.Items.Add($script:S.ColorOption)
[void]$colorCombo.Items.Add($script:S.MonochromeOption)
$colorCombo.SelectedIndex = 0
[void]$stack.Children.Add($colorCombo)

[void]$stack.Children.Add((New-SectionTitle $script:S.Duplex))
$duplexCombo = New-FlatCombo
$duplexCombo.Width = 130
$duplexCombo.HorizontalAlignment = [System.Windows.HorizontalAlignment]::Left
[void]$duplexCombo.Items.Add($script:S.OneSided)
$duplexCombo.SelectedIndex = 0
[void]$stack.Children.Add($duplexCombo)

[void]$stack.Children.Add((New-SectionTitle $script:S.Scale))
$scaleRow = New-Object System.Windows.Controls.StackPanel
$scaleRow.Orientation = [System.Windows.Controls.Orientation]::Horizontal
$scaleBox = New-FlatBox '100'
$scaleBox.Width = 90
$scalePct = New-Object System.Windows.Controls.TextBlock
$scalePct.Text = '%'
$scalePct.Foreground = $fgBrush
$scalePct.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
$scalePct.Margin = [System.Windows.Thickness]::new(8, 0, 0, 0)
[void]$scaleRow.Children.Add($scaleBox)
[void]$scaleRow.Children.Add($scalePct)
[void]$stack.Children.Add($scaleRow)

function Get-CurrentOptions {
    $copies = 1
    if (-not [int]::TryParse($copiesBox.Text, [ref]$copies) -or $copies -lt 1 -or $copies -gt 99) { $copies = 1 }
    $scale = 100
    if (-not [int]::TryParse($scaleBox.Text, [ref]$scale) -or $scale -lt 10 -or $scale -gt 1000) { $scale = 100 }
    $pageMode = 'all'
    if ($radioOdd.IsChecked) { $pageMode = 'odd' }
    elseif ($radioEven.IsChecked) { $pageMode = 'even' }
    elseif ($radioCustom.IsChecked) { $pageMode = 'custom' }
    $duplex = [System.Printing.Duplexing]::OneSided
    $key = [string]$duplexCombo.SelectedItem
    if ($key -eq $script:S.LongEdge) { $duplex = [System.Printing.Duplexing]::TwoSidedLongEdge }
    elseif ($key -eq $script:S.ShortEdge) { $duplex = [System.Printing.Duplexing]::TwoSidedShortEdge }
    return @{
        Queue = [string]$printerCombo.SelectedItem
        Copies = $copies
        Landscape = [bool]$radioLandscape.IsChecked
        Monochrome = ($colorCombo.SelectedIndex -eq 1)
        Duplex = $duplex
        Scale = ([double]$scale / 100.0)
        PageMode = $pageMode
        RangeText = [string]$rangeBox.Text
    }
}

function Refresh-Document {
    $o = Get-CurrentOptions
    $src = New-PrintSource -QueueName $o.Queue -Scale $o.Scale -Landscape $o.Landscape -Monochrome $o.Monochrome -PageMode $o.PageMode -RangeText $o.RangeText
    $viewer.Document = $null
    $script:currentSource = $src
    $viewer.Document = $src.ToFixedDocument()
    $totalBlock.Text = ($script:S.TotalPages -f $src.PageCount)
}

function Update-DuplexOptions {
    $name = [string]$printerCombo.SelectedItem
    $q = $queues | Where-Object { $_.Name -eq $name } | Select-Object -First 1
    $caps = $null
    if ($q) {
        try { $caps = $q.GetPrintCapabilities() } catch { $caps = $null }
    }
    $duplexCombo.Items.Clear()
    [void]$duplexCombo.Items.Add($script:S.OneSided)
    $supported = @()
    if ($caps -and $caps.DuplexingCapability) { $supported = @($caps.DuplexingCapability) }
    if ($supported -contains [System.Printing.Duplexing]::TwoSidedLongEdge) {
        [void]$duplexCombo.Items.Add($script:S.LongEdge)
    }
    if ($supported -contains [System.Printing.Duplexing]::TwoSidedShortEdge) {
        [void]$duplexCombo.Items.Add($script:S.ShortEdge)
    }
    $duplexCombo.IsEnabled = $true
    $duplexCombo.SelectedIndex = 0
}

$refreshTimer = New-Object System.Windows.Threading.DispatcherTimer
$refreshTimer.Interval = [TimeSpan]::FromMilliseconds(350)
$refreshTimer.add_Tick({
    $refreshTimer.Stop()
    Refresh-Document
})

$printerCombo.add_SelectionChanged({
    if ($printerCombo.SelectedItem) {
        Update-DuplexOptions
        Refresh-Document
    }
})
$copiesBox.add_TextChanged({ $refreshTimer.Stop(); $refreshTimer.Start() })
$radioPortrait.add_Checked({ Refresh-Document })
$radioLandscape.add_Checked({ Refresh-Document })
foreach ($rb in @($radioAll, $radioOdd, $radioEven, $radioCustom)) {
    $rb.add_Checked({
        $rangeBox.IsEnabled = $radioCustom.IsChecked
        Refresh-Document
    })
}
$rangeBox.add_TextChanged({ $refreshTimer.Stop(); $refreshTimer.Start() })
$colorCombo.add_SelectionChanged({ Refresh-Document })
$duplexCombo.add_SelectionChanged({ $refreshTimer.Stop(); $refreshTimer.Start() })
$scaleBox.add_TextChanged({ $refreshTimer.Stop(); $refreshTimer.Start() })

$btnPrint.add_Click({
    try {
        $o = Get-CurrentOptions
        $src = New-PrintSource -QueueName $o.Queue -Scale $o.Scale -Landscape $o.Landscape -Monochrome $o.Monochrome -PageMode $o.PageMode -RangeText $o.RangeText
        $printDlg = New-Object System.Windows.Controls.PrintDialog
        $q = $queues | Where-Object { $_.Name -eq $o.Queue } | Select-Object -First 1
        if ($q) { $printDlg.PrintQueue = $q }
        $ticket = $printDlg.PrintTicket
        if ($ticket) {
            $ticket.CopyCount = [int]$o.Copies
            $ticket.PageOrientation = if ($o.Landscape) { [System.Printing.PageOrientation]::Landscape } else { [System.Printing.PageOrientation]::Portrait }
            $ticket.Duplexing = $o.Duplex
            $printDlg.PrintTicket = $ticket
        }
        if ($script:sourceKind -ne 'text') {
            $prevCursor = $window.Cursor
            $window.Cursor = [System.Windows.Input.Cursors]::Wait
            try {
                $indices = $src.SelectedIndices
                $bitmaps = [System.Windows.Media.Imaging.BitmapSource[]]::new($indices.Length)
                for ($i = 0; $i -lt $indices.Length; $i++) {
                    $idx = [int]$indices[$i]
                    if ($idx -lt 0) { continue }
                    if ($script:sourceKind -eq 'pdf') {
                        $bitmaps[$i] = Render-PdfPage -Index $idx -TargetDpi $script:pdfRenderDpi
                    } else {
                        $bitmaps[$i] = $script:imageFrames[$idx]
                    }
                }
                $src = [BitmapPrintSource]::CreateForPrint(
                    $bitmaps, [int[]]$indices,
                    [double[]]$script:srcWidths, [double[]]$script:srcHeights,
                    [double]$o.Scale, $src.PageSize, [bool]$o.Monochrome)
            } finally {
                $window.Cursor = $prevCursor
            }
        }
        $printDlg.PrintDocument($src, $docName)
        $window.Close()
    } catch {
        [System.Windows.MessageBox]::Show($_.Exception.Message, $script:S.AppTitle)
    }
})

if ($printerCombo.Items.Contains($defaultQueue.Name)) {
    $printerCombo.SelectedItem = $defaultQueue.Name
} elseif ($printerCombo.Items.Count -gt 0) {
    $printerCombo.SelectedIndex = 0
} else {
    Update-DuplexOptions
    Refresh-Document
}
$window.Content = $grid
$window.ShowDialog() | Out-Null
exit 0
