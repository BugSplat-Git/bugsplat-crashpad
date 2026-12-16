param(
    [Parameter(Mandatory=$true)][string]$database,
    [Parameter(Mandatory=$true)][string]$appName,
    [Parameter(Mandatory=$true)][string]$version,
    [Parameter(Mandatory=$true)][string]$symbolsDir,
    [Parameter(Mandatory=$true)][string]$clientId,
    [Parameter(Mandatory=$true)][string]$clientSecret
)

# The BugSplat CLI release to download. To move to a newer release, change both values; the
# checksum is in the .sha256 file beside the archive on the release page.
$cliVersion = "0.4.0"
$cliSha256 = "7c73f67c95ceba357097d28d4599c8b5054c74e7c11128e4c2de30d44e319cc8"

$rootPath = Split-Path -Parent $PSScriptRoot
$toolsDir = Join-Path $rootPath "tools\windows"
$cliDir = Join-Path $toolsDir "bugsplat-cli-$cliVersion"
$cli = Join-Path $cliDir "bugsplat.exe"

# Download the BugSplat CLI if this version isn't there yet
if (-not (Test-Path $cli)) {
    $archiveName = "bugsplat-cli-x86_64-pc-windows-msvc.zip"
    $url = "https://github.com/BugSplat-Git/bugsplat-cli/releases/download/v$cliVersion/$archiveName"
    $tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ([System.IO.Path]::GetRandomFileName())
    New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
    $archive = Join-Path $tempDir $archiveName

    try {
        Write-Host "Downloading BugSplat CLI v$cliVersion..."
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $ProgressPreference = "SilentlyContinue"
        Invoke-WebRequest -Uri $url -OutFile $archive -UseBasicParsing

        $actual = (Get-FileHash -Algorithm SHA256 -Path $archive).Hash
        if ($actual -ne $cliSha256) {
            Write-Error "Checksum mismatch for ${archiveName}: expected $cliSha256, got $actual"
            exit 1
        }

        Expand-Archive -Path $archive -DestinationPath (Join-Path $tempDir "extracted") -Force
        New-Item -ItemType Directory -Path $cliDir -Force | Out-Null
        Move-Item -Path (Join-Path $tempDir "extracted\bugsplat.exe") -Destination $cli -Force
        Write-Host "Downloaded BugSplat CLI to $cli"
    }
    catch {
        Write-Error "Failed to download the BugSplat CLI: $_"
        exit 1
    }
    finally {
        Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host "Uploading symbols from $symbolsDir"

# The CLI reads the credentials from the environment, which keeps them off its command line
$env:BUGSPLAT_CLIENT_ID = $clientId
$env:BUGSPLAT_CLIENT_SECRET = $clientSecret

& $cli symbols upload -b $database -a $appName -v $version -d $symbolsDir -f "**/*.pdb" -m

if ($LASTEXITCODE -ne 0) {
    Write-Error "Symbol upload failed with exit code $LASTEXITCODE"
    exit $LASTEXITCODE
}

Write-Host "Symbol upload completed successfully"
