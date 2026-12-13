# Builds LeonidaPatrolInstaller.exe (one self-contained window, mod files + logo embedded).
# Needs only the .NET Framework compiler that ships with Windows.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$tmp = Join-Path ([IO.Path]::GetTempPath()) "lp-installer-build"
if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
New-Item -ItemType Directory $tmp | Out-Null
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem, System.Drawing

# mod files
$zipPath = Join-Path $tmp "payload.zip"
$zip = [IO.Compression.ZipFile]::Open($zipPath, "Create")
$src = Join-Path $root "scripts"
Get-ChildItem $src -Recurse -File | Where-Object { $_.Name -ne "lengths.txt" -and $_.FullName -notmatch '__pycache__' } | ForEach-Object {
    $rel = $_.FullName.Substring($src.Length + 1).Replace('\', '/')
    [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $_.FullName, $rel, "Optimal") | Out-Null
}
$zip.Dispose()

# logo: shrink the banner to 1416 px wide (2x the window) as JPEG
$logoPath = Join-Path $tmp "logo.jpg"
$img = [Drawing.Image]::FromFile((Join-Path $PSScriptRoot "logo.png"))
$w = 1416; $h = [int]($img.Height * $w / $img.Width)
$bmp = New-Object Drawing.Bitmap $w, $h
$g = [Drawing.Graphics]::FromImage($bmp)
$g.InterpolationMode = "HighQualityBicubic"
$g.DrawImage($img, 0, 0, $w, $h)
$g.Dispose(); $img.Dispose()
$enc = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq "image/jpeg" }
$ep = New-Object Drawing.Imaging.EncoderParameters 1
$ep.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), 90L
$bmp.Save($logoPath, $enc, $ep); $bmp.Dispose()

# icon source: the star of the logo, square crop of the original
$iconPng = Join-Path $tmp "icon.png"
$img = [Drawing.Image]::FromFile((Join-Path $PSScriptRoot "logo.png"))
$cs0 = [int]($img.Height * 0.40); $cx0 = [int]($img.Width * 0.5); $cy0 = [int]($img.Height * 0.78)
$ib = New-Object Drawing.Bitmap 256, 256
$ig = [Drawing.Graphics]::FromImage($ib); $ig.InterpolationMode = "HighQualityBicubic"
$ig.DrawImage($img, (New-Object Drawing.Rectangle 0, 0, 256, 256), (New-Object Drawing.Rectangle ($cx0 - $cs0 / 2), ($cy0 - $cs0 / 2), $cs0, $cs0), "Pixel")
$ig.Dispose(); $img.Dispose(); $ib.Save($iconPng, [Drawing.Imaging.ImageFormat]::Png); $ib.Dispose()

$version = (Get-Content (Join-Path $root "mods.json") -Raw | ConvertFrom-Json).version
$cs = (Get-Content (Join-Path $PSScriptRoot "Installer.cs") -Raw).Replace("@VERSION@", $version)
$csPath = Join-Path $tmp "Installer.cs"
[IO.File]::WriteAllText($csPath, $cs, (New-Object Text.UTF8Encoding($true)))
$csc = Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"
$out = Join-Path $root "LeonidaPatrolInstaller.exe"
$refs = @("/r:System.Windows.Forms.dll", "/r:System.Drawing.dll", "/r:System.IO.Compression.dll", "/r:System.IO.Compression.FileSystem.dll")
$res = @("/resource:$zipPath,payload.zip", "/resource:$logoPath,logo.jpg", "/resource:$iconPng,icon.png", "/resource:$(Join-Path $root 'plugins\leonida_native.asi'),leonida_native.asi")

# pass 1: plain build, only used to draw the icon (same drawing code as the program)
$probe = Join-Path $tmp "probe.exe"
& $csc /nologo /target:winexe /optimize+ "/out:$probe" @res @refs $csPath
if ($LASTEXITCODE -ne 0) { throw "csc failed" }
$ico = Join-Path $PSScriptRoot "icon.ico"
if (Test-Path $ico) { Remove-Item $ico }
Start-Process $probe -ArgumentList "--make-icon", "`"$ico`"" -Wait
if (-not (Test-Path $ico)) { throw "icon was not written" }

# pass 2: the real exe with the icon
& $csc /nologo /target:winexe /optimize+ "/win32icon:$ico" "/out:$out" @res @refs $csPath
if ($LASTEXITCODE -ne 0) { throw "csc failed" }
Remove-Item $tmp -Recurse -Force
"Built $out ($([math]::Round((Get-Item $out).Length / 1KB)) KB, version $version)"
