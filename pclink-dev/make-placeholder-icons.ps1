# Draws the placeholder PcLink icon and writes every icon file the app and its packages use.
# Usage: powershell -File make-placeholder-icons.ps1 -Repo F:\Ai\PcLink\pclink
# Geometry is on a 256x256 grid and kept identical between the SVG and the bitmap renderer.
param([Parameter(Mandatory = $true)][string]$Repo)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$ColorA = '#6366F1'
$ColorB = '#7C3AED'

$svg = @"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256" width="256" height="256">
  <defs>
    <linearGradient id="pclink-bg" x1="8" y1="8" x2="248" y2="248" gradientUnits="userSpaceOnUse">
      <stop offset="0" stop-color="$ColorA"/>
      <stop offset="1" stop-color="$ColorB"/>
    </linearGradient>
  </defs>
  <rect x="8" y="8" width="240" height="240" rx="56" fill="url(#pclink-bg)"/>
  <rect x="52" y="60" width="152" height="104" rx="16" fill="none" stroke="#fff" stroke-width="14"/>
  <rect x="118" y="164" width="20" height="24" fill="#fff"/>
  <rect x="84" y="186" width="88" height="14" rx="7" fill="#fff"/>
  <line x1="100" y1="112" x2="156" y2="112" stroke="#fff" stroke-width="10" stroke-linecap="round"/>
  <circle cx="100" cy="112" r="14" fill="#fff"/>
  <circle cx="156" cy="112" r="14" fill="#fff"/>
</svg>
"@

function New-RoundRectPath([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = 2 * $r
    $p.AddArc($x, $y, $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}

function New-IconBitmap([int]$size) {
    $bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)
    $s = [float]($size / 256.0)
    $g.ScaleTransform($s, $s)

    $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.PointF(8, 8)), (New-Object System.Drawing.PointF(248, 248)),
        [System.Drawing.ColorTranslator]::FromHtml($ColorA), [System.Drawing.ColorTranslator]::FromHtml($ColorB))
    $bg.WrapMode = [System.Drawing.Drawing2D.WrapMode]::TileFlipXY
    $g.FillPath($bg, (New-RoundRectPath 8 8 240 240 56))

    $white = [System.Drawing.Brushes]::White
    $frame = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 14)
    $g.DrawPath($frame, (New-RoundRectPath 52 60 152 104 16))
    $g.FillRectangle($white, 118, 164, 20, 24)
    $g.FillPath($white, (New-RoundRectPath 84 186 88 14 7))

    $link = New-Object System.Drawing.Pen([System.Drawing.Color]::White, 10)
    $link.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $link.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $g.DrawLine($link, 100, 112, 156, 112)
    $g.FillEllipse($white, 86, 98, 28, 28)
    $g.FillEllipse($white, 142, 98, 28, 28)

    $g.Dispose()
    return $bmp
}

function Get-PngBytes($bmp) {
    $ms = New-Object System.IO.MemoryStream
    $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    return , $ms.ToArray()
}

# Classic 32-bit DIB icon image (BGRA, bottom-up, followed by the 1-bit AND mask).
function Get-DibBytes($bmp) {
    $w = $bmp.Width; $h = $bmp.Height
    $maskRow = [int]([math]::Ceiling($w / 32.0)) * 4
    $rect = New-Object System.Drawing.Rectangle(0, 0, $w, $h)
    $data = $bmp.LockBits($rect, [System.Drawing.Imaging.ImageLockMode]::ReadOnly, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $stride = $data.Stride
    $px = New-Object byte[] ($stride * $h)
    [System.Runtime.InteropServices.Marshal]::Copy($data.Scan0, $px, 0, $px.Length)
    $bmp.UnlockBits($data)

    $ms = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($ms)
    $bw.Write([int32]40); $bw.Write([int32]$w); $bw.Write([int32]($h * 2))
    $bw.Write([int16]1); $bw.Write([int16]32); $bw.Write([int32]0)
    $bw.Write([int32]($w * $h * 4 + $maskRow * $h))
    $bw.Write([int32]0); $bw.Write([int32]0); $bw.Write([int32]0); $bw.Write([int32]0)
    for ($y = $h - 1; $y -ge 0; $y--) { $bw.Write($px, $y * $stride, $w * 4) }
    for ($y = $h - 1; $y -ge 0; $y--) {
        $row = New-Object byte[] $maskRow
        for ($x = 0; $x -lt $w; $x++) {
            if ($px[$y * $stride + $x * 4 + 3] -eq 0) {
                $i = [int][math]::Floor($x / 8)
                $row[$i] = $row[$i] -bor (0x80 -shr ($x % 8))
            }
        }
        $bw.Write($row)
    }
    $bw.Flush()
    return , $ms.ToArray()
}

# Sizes up to 64 are stored as DIBs, larger ones as PNG (supported since Windows Vista).
function Write-Ico([string]$path, [int[]]$sizes) {
    $images = @(foreach ($s in $sizes) {
        $bmp = New-IconBitmap $s
        $bytes = if ($s -ge 128) { Get-PngBytes $bmp } else { Get-DibBytes $bmp }
        $bmp.Dispose()
        [pscustomobject]@{ Size = $s; Bytes = $bytes }
    })
    $ms = New-Object System.IO.MemoryStream
    $bw = New-Object System.IO.BinaryWriter($ms)
    $bw.Write([int16]0); $bw.Write([int16]1); $bw.Write([int16]$images.Count)
    $offset = 6 + 16 * $images.Count
    foreach ($img in $images) {
        $dim = if ($img.Size -ge 256) { 0 } else { $img.Size }
        $bw.Write([byte]$dim); $bw.Write([byte]$dim); $bw.Write([byte]0); $bw.Write([byte]0)
        $bw.Write([int16]1); $bw.Write([int16]32)
        $bw.Write([int32]$img.Bytes.Length); $bw.Write([int32]$offset)
        $offset += $img.Bytes.Length
    }
    foreach ($img in $images) { $bw.Write($img.Bytes) }
    $bw.Flush()
    [System.IO.File]::WriteAllBytes($path, $ms.ToArray())
    Write-Output ("wrote {0} ({1})" -f $path.Substring($Repo.Length + 1), ($sizes -join ','))
}

function Write-Png([string]$rel, [int]$size) {
    $bmp = New-IconBitmap $size
    $bmp.Save((Join-Path $Repo $rel), [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    Write-Output "wrote $rel ($size)"
}

$utf8 = New-Object System.Text.UTF8Encoding($false)
foreach ($rel in 'res\scalable.svg', 'flutter\assets\icon.svg') {
    [System.IO.File]::WriteAllText((Join-Path $Repo $rel), $svg.Replace("`r`n", "`n"), $utf8)
    Write-Output "wrote $rel"
}

Write-Png 'res\32x32.png' 32
Write-Png 'res\64x64.png' 64
Write-Png 'res\128x128.png' 128
Write-Png 'res\128x128@2x.png' 256
Write-Png 'res\icon.png' 1024
Write-Png 'res\mac-icon.png' 1024

Write-Ico (Join-Path $Repo 'res\icon.ico') @(16, 24, 32, 48, 64, 128, 256)
Write-Ico (Join-Path $Repo 'flutter\windows\runner\resources\app_icon.ico') @(16, 24, 32, 48, 64, 128, 256)
Write-Ico (Join-Path $Repo 'res\tray-icon.ico') @(32)
