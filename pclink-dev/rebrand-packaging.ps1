# Renames RustDesk's Linux/Windows packaging to PcLink inside a RustDesk checkout.
# Usage: powershell -File rebrand-packaging.ps1 -Repo F:\Ai\PcLink\pclink
# Safe to re-run: every rule is idempotent.
param([Parameter(Mandatory = $true)][string]$Repo)

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Update-File([string]$rel, [scriptblock]$transform) {
    $path = Join-Path $Repo $rel
    $old = [IO.File]::ReadAllText($path, $utf8)
    $new = & $transform $old
    if ($new -cne $old) {
        [IO.File]::WriteAllText($path, $new, $utf8)
        Write-Output "updated  $rel"
    } else {
        Write-Output "no change $rel"
    }
}

# Tokens that must keep the upstream spelling: the core library, upstream URLs and the
# DRM capture library path that is compiled into the Rust binary.
$m = [string][char]1
$protect = [ordered]@{
    'liblibrustdesk'      = "${m}A$m"
    'librustdesk'         = "${m}B$m"
    'rustdesk.com'        = "${m}C$m"
    'github.com/rustdesk/rustdesk' = "${m}G$m"
    'github.com/rustdesk' = "${m}D$m"
    'rustdesk-org'        = "${m}E$m"
    '/usr/lib/rustdesk'   = "${m}F$m"
}

function Rename-AllTokens([string]$s) {
    foreach ($k in $protect.Keys) { $s = $s.Replace($k, $protect[$k]) }
    $s = $s.Replace('RustDesk', 'PcLink').Replace('rustdesk', 'pclink')
    foreach ($k in $protect.Keys) { $s = $s.Replace($protect[$k], $k) }
    return $s
}

# 1. Files whose names carry the brand.
$moves = @{
    'res\rustdesk.service'      = 'res\pclink.service'
    'res\rustdesk.desktop'      = 'res\pclink.desktop'
    'res\rustdesk-link.desktop' = 'res\pclink-link.desktop'
}
foreach ($src in $moves.Keys) {
    if (Test-Path (Join-Path $Repo $src)) {
        git -C $Repo mv $src $moves[$src]
        Write-Output "renamed  $src -> $($moves[$src])"
    }
}

# 2. Standalone packaging files: full rename except protected tokens.
$packaging = @(
    'res\pclink.service', 'res\pclink.desktop', 'res\pclink-link.desktop',
    'res\DEBIAN\preinst', 'res\DEBIAN\postinst', 'res\DEBIAN\prerm', 'res\DEBIAN\postrm',
    'res\rpm-flutter.spec', 'res\rpm-flutter-suse.spec',
    'res\PKGBUILD', 'res\pacman_install',
    'appimage\AppImageBuilder-x86_64.yml', 'appimage\AppImageBuilder-aarch64.yml'
)
foreach ($f in $packaging) { Update-File $f { param($s) Rename-AllTokens $s } }

# 3. build.py: only the packaging paths and output names, never the DRM library path.
Update-File 'build.py' {
    param($s)
    $s = $s.Replace('tmpdeb/usr/share/rustdesk', 'tmpdeb/usr/share/pclink')
    $s = $s.Replace("tmpdeb/usr/share/pclink/rustdesk'", "tmpdeb/usr/share/pclink/pclink'")
    $s = $s.Replace('tmpdeb/usr/bin/rustdesk', 'tmpdeb/usr/bin/pclink')
    $s = $s.Replace('res/rustdesk.service', 'res/pclink.service')
    $s = $s.Replace('res/rustdesk.desktop', 'res/pclink.desktop')
    $s = $s.Replace('res/rustdesk-link.desktop', 'res/pclink-link.desktop')
    $s = $s.Replace('applications/rustdesk.desktop', 'applications/pclink.desktop')
    $s = $s.Replace('applications/rustdesk-link.desktop', 'applications/pclink-link.desktop')
    $s = $s.Replace('apps/rustdesk.png', 'apps/pclink.png')
    $s = $s.Replace('apps/rustdesk.svg', 'apps/pclink.svg')
    $s = $s.Replace("'dpkg-deb -b tmpdeb rustdesk.deb;'", "'dpkg-deb -b tmpdeb pclink.deb;'")
    $s = $s.Replace("os.rename('rustdesk.deb', '../rustdesk-%s.deb' % version)", "os.rename('pclink.deb', '../pclink-%s.deb' % version)")
    $s = $s.Replace("os.rename('../rustdesk-%s.deb' % version, f'../{DRM_PACKAGE_NAME}", "os.rename('../pclink-%s.deb' % version, f'../{DRM_PACKAGE_NAME}")
    $s = $s.Replace("DRM_PACKAGE_NAME = 'rustdesk-unattended-wayland'", "DRM_PACKAGE_NAME = 'pclink-unattended-wayland'")
    $s = $s.Replace('content = """Package: rustdesk', 'content = """Package: pclink')
    $s = $s.Replace("line.startswith('Package: rustdesk')", "line.startswith('Package: pclink')")
    $s = $s.Replace("'Conflicts: rustdesk\nReplaces: rustdesk\nProvides: rustdesk\n'", "'Conflicts: pclink\nReplaces: pclink\nProvides: pclink\n'")
    $s = $s.Replace('{flutter_build_dir_2}/rustdesk.exe', '{flutter_build_dir_2}/PcLink.exe')
    $s = $s.Replace("f'./rustdesk-{version}-install.exe'", "f'./pclink-{version}-install.exe'")
    $s = $s.Replace("/rustdesk-{version}-install.exe')", "/pclink-{version}-install.exe')")
    return $s
}
