$ErrorActionPreference = "Stop"
$InformationPreference = "Continue"

Write-Information "--- Vittix Indic Keyboard Verification Pipeline ---"

# Determine repository root based on script location and switch to it
$RepoRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $RepoRoot

# Resolve MSBuild path (Delphi projects compile via msbuild.exe)
$msbuild = "C:\Windows\Microsoft.NET\Framework64\v4.0.30319\msbuild.exe"
if (-not (Test-Path $msbuild)) {
    $msbuild = "msbuild.exe"
}

function Build-Project {
    param([string]$ProjectFile, [string]$Config = "Debug")
    # /t:Build recompiles every unit. The default target reuses .dcu files, which
    # would link units from the Debug test build into the Release applications.
    Write-Information "`n[Build] Building $ProjectFile ($Config)..."
    $process = Start-Process -FilePath $msbuild -ArgumentList "$ProjectFile", "/t:Build", "/p:Config=$Config", "/p:Platform=Win32", "/v:minimal" -NoNewWindow -Wait -PassThru
    if ($process.ExitCode -ne 0) {
        Write-Error "Build failed for $ProjectFile with exit code $($process.ExitCode)"
        exit $process.ExitCode
    }
}

# 1. Build DUnitX test project
Build-Project "Tests\VittixIndicTests.dproj"

# 2. Run Tests
Write-Information "`n[Test] Running Tests..."
$testExe = "build\Win32\VittixIndicTests.exe"
if (-not (Test-Path $testExe)) {
    Write-Error "Test executable not found: $testExe"
    exit 1
}
$process = Start-Process -FilePath $testExe -NoNewWindow -Wait -PassThru
if ($process.ExitCode -ne 0) {
    Write-Error "Tests failed with exit code $($process.ExitCode)"
    exit $process.ExitCode
}

# 3. Build Keyboard application
# The two applications ship in the installer, so they are built as Release.
Build-Project "Keyboard\VittixIndicKeyboard.dproj" "Release"

# 4. Build Layout Editor
Build-Project "LayoutEditor\VittixIndicEditor.dproj" "Release"

# 4.5 Optional code signing (docs/RELEASE.md).
# Runs only when BOTH environment variables are set; the pipeline stays green
# without them. SIGNTOOL_PATH = full path to signtool.exe (Windows SDK);
# SIGN_PFX_PATH = the code-signing certificate (.pfx); SIGN_PFX_PASSWORD is
# read inside the tool call, never echoed.
$signtool = $env:SIGNTOOL_PATH
$signPfx = $env:SIGN_PFX_PATH
if ($signtool -and (Test-Path $signtool) -and $signPfx -and (Test-Path $signPfx)) {
    Write-Information "`n[Sign] Code-signing exes with signtool..."
    foreach ($exe in @("build\Win32\VittixIndicKeyboard.exe", "build\Win32\VittixIndicEditor.exe")) {
        if (Test-Path $exe) {
            $signProc = Start-Process -FilePath $signtool -ArgumentList "sign", "/fd", "SHA256", "/tr", "http://timestamp.digicert.com", "/td", "SHA256", "/f", "`"$signPfx`"", "/p", "`"$env:SIGN_PFX_PASSWORD`"", "`"$exe`"" -NoNewWindow -Wait -PassThru
            if ($signProc.ExitCode -ne 0) {
                Write-Error "signtool failed for $exe with exit code $($signProc.ExitCode)"
                exit $signProc.ExitCode
            }
            Write-Information "[Sign] Signed $exe"
        }
    }
} else {
    Write-Information "Code signing skipped (set SIGNTOOL_PATH and SIGN_PFX_PATH to enable; see docs/RELEASE.md)."
}

# 5. Static Checks
Write-Information "`n[Static Analysis] Validating Layouts, Documentation, and Repository hygiene..."

# 5.1 Required documentation check
$requiredDocs = @("README.md", "LICENSE.txt")
foreach ($doc in $requiredDocs) {
    if (-not (Test-Path $doc)) {
        Write-Error "Required document missing: $doc"
        exit 1
    }
    $content = Get-Content $doc -Raw
    if ([string]::IsNullOrWhiteSpace($content)) {
        Write-Error "Required document is empty: $doc"
        exit 1
    }
}

# 5.2 Layout JSON validation
$layoutFiles = Get-ChildItem -Path "layouts" -Filter "*.json" -Recurse -File
$layoutIds = @{}
Add-Type -AssemblyName System.Web.Extensions
$js = New-Object System.Web.Script.Serialization.JavaScriptSerializer
foreach ($file in $layoutFiles) {
    try {
        $raw = Get-Content $file.FullName -Raw
        $json = $js.DeserializeObject($raw)
    } catch {
        Write-Error "Failed to parse JSON in $($file.FullName): $($_.Exception.Message)"
        exit 1
    }
    if (-not $json.ContainsKey("layout_id")) {
        Write-Error "Layout missing layout_id property: $($file.FullName)"
        exit 1
    }
    $id = $json["layout_id"]
    if ([string]::IsNullOrWhiteSpace($id)) {
        Write-Error "layout_id is empty in $($file.FullName)"
        exit 1
    }
    if ($layoutIds.ContainsKey($id)) {
        Write-Error "Duplicate layout_id '$id' found in $($file.FullName) (already seen in $($layoutIds[$id]))"
        exit 1
    }
    $layoutIds[$id] = $file.FullName
}
Write-Information "Found $($layoutFiles.Count) valid unique layouts."

# 5.3 Installer validation
$installerScript = "installer\InnoSetup.iss"
if (-not (Test-Path $installerScript)) {
    Write-Error "Installer script missing: $installerScript"
    exit 1
}
Write-Information "Installer script found."
$iscc = $env:ISCC_PATH
if ($iscc -and -not (Test-Path -LiteralPath $iscc -PathType Leaf)) {
    throw "ISCC_PATH does not point to a compiler: $iscc"
}
if (-not $iscc) {
    $isccCommand = Get-Command ISCC.exe -CommandType Application -ErrorAction SilentlyContinue
    if ($isccCommand) {
        $iscc = $isccCommand.Source
    }
}
if (-not $iscc) {
    $installRoots = @($env:ProgramFiles, ${env:ProgramFiles(x86)})
    if ($env:LOCALAPPDATA) {
        $installRoots += Join-Path $env:LOCALAPPDATA 'Programs'
    }
    foreach ($version in @(7, 6)) {
        foreach ($installRoot in $installRoots) {
            if (-not $installRoot) { continue }
            $candidate = Join-Path $installRoot "Inno Setup $version\ISCC.exe"
            if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                $iscc = $candidate
                break
            }
        }
        if ($iscc) { break }
    }
}
if ($iscc) {
    Write-Information "Inno Setup compiler: $iscc"
    Write-Information "`n[Build] Building Installer..."
    $process = Start-Process -FilePath $iscc -ArgumentList "`"$installerScript`"" -NoNewWindow -Wait -PassThru
    if ($process.ExitCode -ne 0) {
        Write-Error "Installer build failed with exit code $($process.ExitCode)"
        exit $process.ExitCode
    }
} else {
    Write-Information "Inno Setup compiler (ISCC.exe) not found; installer build skipped. Install Inno Setup 6/7 or set ISCC_PATH."
}

# 5.4 Repository hygiene – whitespace check
Write-Information "`n[Git] Running whitespace check..."
git diff --check
if ($LASTEXITCODE -ne 0) {
    Write-Error "git diff --check reported whitespace errors"
    exit $LASTEXITCODE
}

Write-Information "`n[Success] Verification pipeline completed successfully!"
exit 0
