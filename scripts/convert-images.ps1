<#
.SYNOPSIS
  Converts images into Kindle-ready sleep screen files.

.DESCRIPTION
  Writes one grayscale PNG per image, sized to the Kindle screen (default
  600x800, Kindle 10th generation), with 16 gray levels and Floyd-Steinberg
  dithering. The Kindle then only decodes and draws the file on each wake-up,
  without scaling or color conversion.

  Source images are never modified. Results go to a separate folder
  (default: <InputFolder>\kindle-ready). Files that are already converted and
  newer than their source are skipped unless -Force is given.

  Two engines produce the same output format:
    - ImageMagick, when installed (better resampling, reads webp/heic/avif).
    - Builtin, using the image library that ships with Windows. Nothing has to
      be installed. It cannot read webp, heic or avif.
  -Engine Auto (default) uses ImageMagick when found and Builtin otherwise.

  Works on Windows PowerShell 5.1 and PowerShell 7.

.PARAMETER InputFolder
  Folder with the source images (not searched recursively). Asked for when
  omitted.

.PARAMETER OutputFolder
  Where the PNG files are written. Default: <InputFolder>\kindle-ready.

.PARAMETER Mode
  Auto (default): portrait images fill the screen (center crop), landscape
  images fit inside it with borders. Fill: always crop. Fit: always borders.

.PARAMETER Rotate
  Rotate landscape images 90 degrees so they use the whole portrait screen.

.PARAMETER Background
  Border color for Fit, and the color behind transparent pixels. White
  (default) or Black.

.PARAMETER Dither
  FloydSteinberg (default) or None.

.PARAMETER Width
  Target width in pixels. Default 600.

.PARAMETER Height
  Target height in pixels. Default 800.

.PARAMETER Engine
  Auto (default), Builtin or ImageMagick.

.PARAMETER Force
  Convert again even when the output is up to date.

.EXAMPLE
  .\scripts\convert-images.ps1 -InputFolder "C:\Pictures\Kindle"

.EXAMPLE
  .\scripts\convert-images.ps1 -InputFolder "C:\Pictures" -Mode Fill -Rotate -Engine Builtin
#>
[CmdletBinding()]
param(
    [string]$InputFolder,
    [string]$OutputFolder,
    [ValidateSet('Auto', 'Fill', 'Fit')][string]$Mode = 'Auto',
    [switch]$Rotate,
    [ValidateSet('White', 'Black')][string]$Background = 'White',
    [ValidateSet('FloydSteinberg', 'None')][string]$Dither = 'FloydSteinberg',
    [ValidateRange(100, 4000)][int]$Width = 600,
    [ValidateRange(100, 4000)][int]$Height = 800,
    [ValidateSet('Auto', 'Builtin', 'ImageMagick')][string]$Engine = 'Auto',
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

$builtinExtensions = @('.jpg', '.jpeg', '.png', '.bmp', '.gif', '.tif', '.tiff')
$magickOnlyExtensions = @('.webp', '.heic', '.heif', '.avif')
$allExtensions = $builtinExtensions + $magickOnlyExtensions

# Builtin engine. The pixel loop (grayscale, 16 levels, error diffusion) runs
# in C# compiled by Add-Type: a PowerShell loop over 480 000 pixels takes
# several seconds per image.
$builtinSource = @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;

public static class RIKindleImage
{
    public static void Convert(string src, string dst, int width, int height,
        string mode, bool rotate, bool blackBackground, bool dither)
    {
        // Read through a memory stream so the source file is not kept locked.
        byte[] data = File.ReadAllBytes(src);
        using (MemoryStream ms = new MemoryStream(data))
        using (Image loaded = Image.FromStream(ms))
        using (Bitmap img = new Bitmap(loaded))
        {
            RotateFlipType exif = OrientationToRotateFlip(GetOrientation(loaded));
            if (exif != RotateFlipType.RotateNoneFlipNone)
            {
                img.RotateFlip(exif);
            }
            if (rotate && img.Width > img.Height)
            {
                img.RotateFlip(RotateFlipType.Rotate90FlipNone);
            }

            bool fill;
            if (mode == "Fill") { fill = true; }
            else if (mode == "Fit") { fill = false; }
            else { fill = img.Height >= img.Width; }

            using (Bitmap canvas = new Bitmap(width, height, PixelFormat.Format24bppRgb))
            {
                using (Graphics g = Graphics.FromImage(canvas))
                {
                    g.Clear(blackBackground ? Color.Black : Color.White);
                    g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                    g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                    g.CompositingQuality = CompositingQuality.HighQuality;
                    g.SmoothingMode = SmoothingMode.HighQuality;

                    double sx = (double)width / img.Width;
                    double sy = (double)height / img.Height;
                    double s = fill ? Math.Max(sx, sy) : Math.Min(sx, sy);
                    int dw = (int)Math.Round(img.Width * s);
                    int dh = (int)Math.Round(img.Height * s);
                    int dx = (width - dw) / 2;
                    int dy = (height - dh) / 2;

                    using (ImageAttributes attr = new ImageAttributes())
                    {
                        // Avoids a faint dark seam along the image edges.
                        attr.SetWrapMode(WrapMode.TileFlipXY);
                        g.DrawImage(img, new Rectangle(dx, dy, dw, dh),
                            0, 0, img.Width, img.Height, GraphicsUnit.Pixel, attr);
                    }
                }
                using (Bitmap gray = ToGray16(canvas, dither))
                {
                    gray.Save(dst, ImageFormat.Png);
                }
            }
        }
    }

    // 16 gray levels (0, 17, ..., 255) as an 8-bit indexed bitmap with a gray
    // palette, so the PNG stays small. Optional Floyd-Steinberg diffusion.
    static Bitmap ToGray16(Bitmap src, bool dither)
    {
        int w = src.Width;
        int h = src.Height;
        Rectangle r = new Rectangle(0, 0, w, h);

        BitmapData sd = src.LockBits(r, ImageLockMode.ReadOnly, PixelFormat.Format24bppRgb);
        int sStride = sd.Stride;
        byte[] sbuf = new byte[sStride * h];
        Marshal.Copy(sd.Scan0, sbuf, 0, sbuf.Length);
        src.UnlockBits(sd);

        float[] lum = new float[w * h];
        for (int y = 0; y < h; y++)
        {
            for (int x = 0; x < w; x++)
            {
                int i = y * sStride + x * 3;
                lum[y * w + x] = 0.114f * sbuf[i] + 0.587f * sbuf[i + 1] + 0.299f * sbuf[i + 2];
            }
        }

        Bitmap dst = new Bitmap(w, h, PixelFormat.Format8bppIndexed);
        ColorPalette pal = dst.Palette;
        for (int i = 0; i < 256; i++)
        {
            pal.Entries[i] = Color.FromArgb(i, i, i);
        }
        dst.Palette = pal;

        BitmapData dd = dst.LockBits(r, ImageLockMode.WriteOnly, PixelFormat.Format8bppIndexed);
        int dStride = dd.Stride;
        byte[] dbuf = new byte[dStride * h];
        for (int y = 0; y < h; y++)
        {
            for (int x = 0; x < w; x++)
            {
                int idx = y * w + x;
                float old = lum[idx];
                if (old < 0f) { old = 0f; }
                if (old > 255f) { old = 255f; }
                int level = (int)Math.Round(old / 17f);
                if (level > 15) { level = 15; }
                int v = level * 17;
                dbuf[y * dStride + x] = (byte)v;

                if (dither)
                {
                    float err = old - v;
                    if (x + 1 < w) { lum[idx + 1] += err * 7f / 16f; }
                    if (y + 1 < h)
                    {
                        if (x > 0) { lum[idx + w - 1] += err * 3f / 16f; }
                        lum[idx + w] += err * 5f / 16f;
                        if (x + 1 < w) { lum[idx + w + 1] += err * 1f / 16f; }
                    }
                }
            }
        }
        Marshal.Copy(dbuf, 0, dd.Scan0, dbuf.Length);
        dst.UnlockBits(dd);
        return dst;
    }

    // Phone photos store their rotation in the EXIF Orientation tag (0x0112).
    static int GetOrientation(Image img)
    {
        foreach (int id in img.PropertyIdList)
        {
            if (id == 0x0112)
            {
                PropertyItem p = img.GetPropertyItem(id);
                if (p.Value != null && p.Value.Length >= 2)
                {
                    return BitConverter.ToUInt16(p.Value, 0);
                }
            }
        }
        return 1;
    }

    static RotateFlipType OrientationToRotateFlip(int o)
    {
        switch (o)
        {
            case 2: return RotateFlipType.RotateNoneFlipX;
            case 3: return RotateFlipType.Rotate180FlipNone;
            case 4: return RotateFlipType.RotateNoneFlipY;
            case 5: return RotateFlipType.Rotate90FlipX;
            case 6: return RotateFlipType.Rotate90FlipNone;
            case 7: return RotateFlipType.Rotate270FlipX;
            case 8: return RotateFlipType.Rotate270FlipNone;
            default: return RotateFlipType.RotateNoneFlipNone;
        }
    }
}
'@

function Initialize-BuiltinEngine {
    if ('RIKindleImage' -as [type]) { return }
    Add-Type -AssemblyName System.Drawing
    # On PowerShell 7 the drawing types live in two assemblies; on 5.1 in one.
    $refs = @(
        [System.Drawing.Bitmap].Assembly.Location,
        [System.Drawing.Rectangle].Assembly.Location,
        [System.Drawing.Color].Assembly.Location
    ) | Select-Object -Unique
    Add-Type -TypeDefinition $builtinSource -ReferencedAssemblies $refs
}

function Convert-WithMagick {
    param([string]$Source, [string]$Destination, [string]$MagickPath)

    $first = $Source + '[0]' # first frame of animated GIFs
    $dims = & $MagickPath $first -auto-orient -format '%w %h' info: 2>&1
    if ($LASTEXITCODE -ne 0) { throw "ImageMagick could not read the file: $dims" }
    $parts = ("$dims".Trim() -split '\s+')
    $w = [int]$parts[0]
    $h = [int]$parts[1]

    $im = @($first, '-auto-orient')
    if ($Rotate -and $w -gt $h) {
        $im += '-rotate', '90'
        $t = $w; $w = $h; $h = $t
    }
    $fill = switch ($Mode) { 'Fill' { $true } 'Fit' { $false } default { $h -ge $w } }
    $geometry = "${Width}x${Height}"

    $im += '-background', $Background.ToLowerInvariant(), '-alpha', 'remove', '-alpha', 'off'
    if ($fill) { $im += '-resize', "$geometry^" } else { $im += '-resize', $geometry }
    $im += '-gravity', 'center', '-extent', $geometry, '-colorspace', 'Gray'
    if ($Dither -eq 'None') { $im += '+dither' } else { $im += '-dither', 'FloydSteinberg' }
    $im += '-posterize', '16', '-strip', "PNG:$Destination"

    $out = & $MagickPath @im 2>&1
    if ($LASTEXITCODE -ne 0) { throw "ImageMagick failed: $out" }
}

# Folders

if (-not $InputFolder) {
    $InputFolder = Read-Host 'Folder with the images to convert'
}
$InputFolder = $InputFolder.Trim().Trim('"')
if (-not (Test-Path -LiteralPath $InputFolder -PathType Container)) {
    throw "Folder not found: $InputFolder"
}
$inputPath = (Resolve-Path -LiteralPath $InputFolder).ProviderPath.TrimEnd('\', '/')

if (-not $OutputFolder) {
    $OutputFolder = Join-Path $inputPath 'kindle-ready'
}
$outputPath = [System.IO.Path]::GetFullPath($OutputFolder.Trim().Trim('"')).TrimEnd('\', '/')
if ([string]::Equals($outputPath, $inputPath, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw 'OutputFolder must be different from InputFolder, so the source images are never overwritten.'
}

# Engine

$magick = Get-Command magick -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if ($Engine -eq 'ImageMagick' -and -not $magick) {
    throw 'ImageMagick not found. Install it with: winget install ImageMagick.ImageMagick (then open a new terminal), or run with -Engine Builtin.'
}
$useMagick = ($Engine -eq 'ImageMagick') -or ($Engine -eq 'Auto' -and $magick)
if ($useMagick) {
    $engineName = "ImageMagick ($($magick.Source))"
} else {
    Initialize-BuiltinEngine
    $engineName = 'Builtin (Windows)'
}

# Files and output names. Two sources with the same base name (a.jpg, a.png)
# would map to the same a.png, so those keep their extension in the name.

$files = @(Get-ChildItem -LiteralPath $inputPath -File |
    Where-Object { $allExtensions -contains $_.Extension.ToLowerInvariant() } |
    Sort-Object Name)

if ($files.Count -eq 0) {
    Write-Host "No supported images in $inputPath"
    Write-Host "Supported: $($allExtensions -join ', ')"
    return
}

$nameCount = @{}
foreach ($f in $files) {
    $key = $f.BaseName.ToLowerInvariant()
    $nameCount[$key] = 1 + [int]$nameCount[$key]
}

New-Item -ItemType Directory -Force -Path $outputPath | Out-Null

Write-Host "Engine:  $engineName"
Write-Host "Input:   $inputPath"
Write-Host "Output:  $outputPath"
Write-Host "Format:  ${Width}x${Height}, 16 grays, dither $Dither, mode $Mode, rotate $([bool]$Rotate), background $Background"
Write-Host ''

$converted = 0
$upToDate = 0
$unsupported = New-Object System.Collections.Generic.List[string]
$failed = New-Object System.Collections.Generic.List[string]
$index = 0

foreach ($f in $files) {
    $index++
    $ext = $f.Extension.ToLowerInvariant()
    $base = $f.BaseName
    if ($nameCount[$base.ToLowerInvariant()] -gt 1) {
        $base = $base + '-' + $ext.TrimStart('.')
    }
    $destination = Join-Path $outputPath ($base + '.png')

    if (-not $Force -and (Test-Path -LiteralPath $destination) -and
        (Get-Item -LiteralPath $destination).LastWriteTime -ge $f.LastWriteTime) {
        $upToDate++
        continue
    }
    if (-not $useMagick -and $builtinExtensions -notcontains $ext) {
        $unsupported.Add($f.Name)
        continue
    }

    Write-Host ("[{0}/{1}] {2}" -f $index, $files.Count, $f.Name)
    # Write to a temporary file first, so a failure never leaves a broken PNG.
    $temp = $destination + '.tmp'
    try {
        if ($useMagick) {
            Convert-WithMagick -Source $f.FullName -Destination $temp -MagickPath $magick.Source
        } else {
            [RIKindleImage]::Convert($f.FullName, $temp, $Width, $Height, $Mode,
                [bool]$Rotate, ($Background -eq 'Black'), ($Dither -ne 'None'))
        }
        Move-Item -LiteralPath $temp -Destination $destination -Force
        $converted++
    } catch {
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force }
        $message = $_.Exception.Message
        if ($_.Exception.InnerException) { $message = $_.Exception.InnerException.Message }
        $failed.Add("$($f.Name): $message")
    }
}

$totalBytes = (Get-ChildItem -LiteralPath $outputPath -File -Filter '*.png' | Measure-Object -Property Length -Sum).Sum

Write-Host ''
Write-Host "Converted:   $converted"
Write-Host "Up to date:  $upToDate"
if ($unsupported.Count -gt 0) {
    Write-Host "Skipped:     $($unsupported.Count) (format needs ImageMagick: $($unsupported -join ', '))"
    Write-Host '             Install it with: winget install ImageMagick.ImageMagick'
}
if ($failed.Count -gt 0) {
    Write-Host "Failed:      $($failed.Count)"
    foreach ($line in $failed) { Write-Host "  $line" }
}
Write-Host ("Output size: {0:N0} KB in {1}" -f ($totalBytes / 1KB), $outputPath)
Write-Host ''
Write-Host 'Copy the PNG files to the image folder on the Kindle.'

if ($failed.Count -gt 0) { exit 1 }
