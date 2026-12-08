$ErrorActionPreference = "Stop"

$runtimeDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$downloadsDir = Join-Path $runtimeDir "downloads"
$sourcesDir = Join-Path $runtimeDir "sources"

New-Item -ItemType Directory -Force -Path $downloadsDir | Out-Null
New-Item -ItemType Directory -Force -Path $sourcesDir | Out-Null

$items = @(
    @{
        Name = "busybox-1.38.0"
        # busybox.net times out from GitHub-hosted runners; this repo hosts the
        # identical archive as a release asset and keeps upstream as a fallback.
        Url = "https://github.com/1992-02-08/operit2-multiplatform-build/releases/download/android-runtime-sources-v1/busybox-1.38.0.tar.bz2"
        Mirrors = @("https://busybox.net/downloads/busybox-1.38.0.tar.bz2")
        Archive = "busybox-1.38.0.tar.bz2"
        Sha256 = "34F9EA6FF8636F2C9241153B9114EEFA9E65674A45318AE1EF95BB5F31C53BB2"
        Extracted = "busybox-1.38.0"
    },
    @{
        Name = "termux-proot-v5.1.107.78"
        Url = "https://github.com/termux/proot/archive/refs/tags/v5.1.107.78.tar.gz"
        Mirrors = @("https://codeload.github.com/termux/proot/tar.gz/refs/tags/v5.1.107.78")
        Archive = "termux-proot-v5.1.107.78.tar.gz"
        Sha256 = "F3377BA49DCD833370420C34C5081B4C243ECBB85B2A9881A4F4586012599AFA"
        Extracted = "proot-5.1.107.78"
    },
    @{
        Name = "talloc-2.4.3"
        Url = "https://www.samba.org/ftp/talloc/talloc-2.4.3.tar.gz"
        Mirrors = @("https://download.samba.org/pub/talloc/talloc-2.4.3.tar.gz")
        Archive = "talloc-2.4.3.tar.gz"
        Sha256 = "DC46C40B9F46BB34DD97FE41F548B0E8B247B77A918576733C528E83ABD854DD"
        Extracted = "talloc-2.4.3"
    },
    @{
        Name = "bash-5.2.37"
        Url = "https://ftp.gnu.org/gnu/bash/bash-5.2.37.tar.gz"
        Mirrors = @("https://mirrors.kernel.org/gnu/bash/bash-5.2.37.tar.gz")
        Archive = "bash-5.2.37.tar.gz"
        Sha256 = "9599B22ECD1D5787AD7D3B7BF0C59F312B3396D1E281175DD1F8A4014DA621FF"
        Extracted = "bash-5.2.37"
    }
)

# These are large downloads from a handful of volunteer-run mirrors, and a single
# connection timeout used to abort the whole Android build before it started.
function Get-VerifiedArchive {
    param($Item, [string] $Path)

    if (Test-Path -LiteralPath $Path) {
        if ((Get-FileHash -Algorithm SHA256 -Path $Path).Hash.ToUpperInvariant() -eq $Item.Sha256) {
            Write-Host "Reusing cached $($Item.Archive)"
            return
        }
        Remove-Item -LiteralPath $Path -Force
    }

    $uris = @($Item.Url) + @($Item.Mirrors | Where-Object { $_ })
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        foreach ($uri in $uris) {
            try {
                Write-Host "Downloading $($Item.Name) from $uri (attempt $attempt)"
                Invoke-WebRequest -Uri $uri -OutFile $Path -TimeoutSec 300 -MaximumRetryCount 1
                if ((Get-FileHash -Algorithm SHA256 -Path $Path).Hash.ToUpperInvariant() -eq $Item.Sha256) {
                    return
                }
                Write-Warning "$($Item.Archive) SHA256 mismatch from $uri"
            } catch {
                Write-Warning "$uri failed: $($_.Exception.Message)"
            }
            if (Test-Path -LiteralPath $Path) {
                Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
            }
        }
        Start-Sleep -Seconds (15 * $attempt)
    }
    throw "Could not download a verified $($item.Archive) from any source"
}

foreach ($item in $items) {
    $archivePath = Join-Path $downloadsDir $item.Archive
    Get-VerifiedArchive -Item $item -Path $archivePath

    $actualSha256 = (Get-FileHash -Algorithm SHA256 -Path $archivePath).Hash.ToUpperInvariant()
    if ($actualSha256 -ne $item.Sha256) {
        throw "$($item.Archive) SHA256 mismatch: $actualSha256"
    }

    $extractPath = Join-Path $sourcesDir $item.Extracted
    if (Test-Path $extractPath) {
        Remove-Item -LiteralPath $extractPath -Recurse -Force
    }

    tar -xf $archivePath -C $sourcesDir
}
