param(
    [switch]$TestWheel,
    [string]$SignToolCommand
)

$ErrorActionPreference = 'Stop'

if ($PSBoundParameters.ContainsKey('SignToolCommand') -and
    ($SignToolCommand -cnotmatch '(?<!\$)\$f' -or $SignToolCommand -match '["\r\n]')) {
    throw 'The SignTool command must include a literal $f. Use $q instead of double quotes.'
}

$platformRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$root = Split-Path -Parent (Split-Path -Parent $platformRoot)
$scriptFile = Join-Path $platformRoot 'EasyRob.iss'
$versionScript = Join-Path $root 'packaging\shared\release_version.py'
$scriptContent = Get-Content -LiteralPath $scriptFile -Raw
if ($scriptContent -notmatch '__EASYROB_VERSION__') {
    throw "The Windows installer template does not contain the __EASYROB_VERSION__ placeholder: $scriptFile"
}

$outputDir = Join-Path $root "dist\windows"
if ($SignToolCommand) {
    $outputDir = Join-Path $outputDir 'release'
}
$generatedScriptFile = Join-Path $platformRoot 'EasyRob.generated.iss'

if (-not (Test-Path -LiteralPath $outputDir)) {
    New-Item -ItemType Directory -Path $outputDir | Out-Null
}

$requiredFiles = @(
    'EasyRob.iss',
    'scripts\install_easyrob.ps1',
    'scripts\launch_easyrob.pyw',
    'scripts\uninstall_easyrob.ps1',
    'assets\micromamba-win-64.exe',
    'assets\Robert_icon.ico'
)

foreach ($file in $requiredFiles) {
    $path = Join-Path $platformRoot $file
    if (-not (Test-Path -LiteralPath $path)) {
        throw "Required installer file is missing: $path"
    }
}

$sharedEnvFile = Join-Path $root 'packaging\shared\env_robert.yaml'
if (-not (Test-Path -LiteralPath $sharedEnvFile)) {
    throw "Required shared environment file is missing: $sharedEnvFile"
}
$wheelName = 'unused.whl'
$wheelFlag = '0'
if ($TestWheel) {
    $wheelDirectory = Join-Path $root 'packaging\shared\assets'
    $robertWheels = @()
    if (Test-Path -LiteralPath $wheelDirectory -PathType Container) {
        $robertWheels = @(Get-ChildItem -LiteralPath $wheelDirectory -Filter 'robert-*.whl' -File)
    }
    if ($robertWheels.Count -ne 1) {
        throw "Expected one bundled ROBERT wheel in packaging\shared\assets, found $($robertWheels.Count)."
    }
    $wheelName = $robertWheels[0].Name
    $wheelFlag = '1'
    $version = & python $versionScript --wheel $robertWheels[0].FullName
}
else {
    $version = & python $versionScript
}
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($version)) {
    throw 'Could not determine the shared ROBERT release version.'
}
$version = $version.Trim()
$outputFile = Join-Path $outputDir "easyrob-$version.exe"
$checkmlEnvFile = Join-Path $root 'packaging\shared\env_checkml.yaml'
$checkmlIconFile = Join-Path $platformRoot 'assets\CheckML_icon.ico'
foreach ($requiredFile in @($checkmlEnvFile, $checkmlIconFile)) {
    if (-not (Test-Path -LiteralPath $requiredFile)) {
        throw "Required CheckML input is missing: $requiredFile"
    }
}

$prepareScript = Join-Path $root 'packaging\shared\prepare_environment.py'
$environmentDir = Join-Path $platformRoot '.build\environments'
$environmentArguments = @('--version', $version)
if ($TestWheel) {
    $environmentArguments = @('--test-wheel')
}
foreach ($template in @($sharedEnvFile, $checkmlEnvFile)) {
    $environmentName = [IO.Path]::GetFileName($template)
    & python $prepareScript $template (Join-Path $environmentDir $environmentName) @environmentArguments
    if ($LASTEXITCODE -ne 0) {
        throw "Could not prepare the installer environment: $template"
    }
}
$easyrobEnvReference = '.build\environments\env_robert.yaml'
$checkmlEnvReference = '..\environments\env_checkml.yaml'

$isccCandidates = @(
    "$env:ProgramFiles\Inno Setup 7\ISCC.exe",
    "${env:ProgramFiles(x86)}\Inno Setup 7\ISCC.exe",
    "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
)

$iscc = $isccCandidates |
    Where-Object { Test-Path -LiteralPath $_ } |
    Select-Object -First 1

if (-not $iscc) {
    throw 'Inno Setup 6 or 7 was not found. Install it before building EasyRob.'
}

function Invoke-InnoCompiler {
    param(
        [string]$Script,
        [string]$Installer
    )

    $compilerOptions = @()
    if ($TestWheel) {
        $compilerOptions += '/DUseFastCompression'
    }
    if (-not $SignToolCommand) {
        & $iscc @compilerOptions $Script
        if ($LASTEXITCODE -ne 0) {
            throw "Inno Setup failed with exit code $LASTEXITCODE."
        }
        return
    }

    $signingOutput = Join-Path $outputDir ('.signing-' + [guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($signingOutput)
    try {
        $compilerOptions += @(
            '/DEnableReleaseSigning',
            "/SReleaseSigner=$SignToolCommand",
            "/O$signingOutput"
        )
        & $iscc @compilerOptions $Script
        if ($LASTEXITCODE -ne 0) {
            throw "Inno Setup signing failed with exit code $LASTEXITCODE."
        }

        $candidate = Join-Path $signingOutput ([IO.Path]::GetFileName($Installer))
        $signature = Get-AuthenticodeSignature -LiteralPath $candidate
        if ($signature.Status -ne 'Valid' -or -not $signature.TimeStamperCertificate) {
            throw "Inno Setup did not produce a valid, timestamped Authenticode signature for $Installer."
        }
        Move-Item -LiteralPath $candidate -Destination $Installer -Force
    }
    finally {
        Get-ChildItem -LiteralPath $signingOutput -Force -File | ForEach-Object {
            Remove-Item -LiteralPath $_.FullName -Force
        }
        [IO.Directory]::Delete($signingOutput)
    }
}

Write-Host "Compiling EasyRob with: $iscc"
$generatedScriptContent = $scriptContent.Replace('..\shared\env.yaml', $easyrobEnvReference).Replace('SharedEnvFileName "env.yaml"', 'SharedEnvFileName "env_robert.yaml"').Replace('__EASYROB_VERSION__', $version).Replace('__ROBERT_WHEEL_NAME__', $wheelName).Replace('__USE_BUNDLED_WHEEL__', $wheelFlag)
[System.IO.File]::WriteAllText($generatedScriptFile, $generatedScriptContent, [System.Text.UTF8Encoding]::new($false))
Push-Location $platformRoot
try {
    Invoke-InnoCompiler -Script $generatedScriptFile -Installer $outputFile
}
finally {
    Pop-Location
    if (Test-Path -LiteralPath $generatedScriptFile) {
        Remove-Item -LiteralPath $generatedScriptFile -Force
    }
}

if (-not (Test-Path -LiteralPath $outputFile)) {
    throw "Compilation finished but the installer was not found: $outputFile"
}

$sizeMb = [math]::Round((Get-Item -LiteralPath $outputFile).Length / 1MB, 2)
Write-Host "Installer created successfully:"
Write-Host "  $outputFile"
Write-Host "  Size: $sizeMb MB"

$checkmlSourceDir = Join-Path $platformRoot '.build\checkml-sources'
$renderer = Join-Path $root 'packaging\shared\render_variant.py'
& python $renderer windows $checkmlSourceDir
if ($LASTEXITCODE -ne 0) {
    throw 'Could not render CheckML installer sources.'
}
$checkmlScriptFile = Join-Path $checkmlSourceDir 'CheckML.iss'
$checkmlGeneratedFile = Join-Path $checkmlSourceDir 'CheckML.generated.iss'
$checkmlOutputFile = Join-Path $outputDir "checkml-$version.exe"
$checkmlScriptContent = (Get-Content -LiteralPath $checkmlScriptFile -Raw).Replace('..\..\..\shared\env_checkml.yaml', $checkmlEnvReference).Replace('__CHECKML_VERSION__', $version).Replace('__ROBERT_WHEEL_NAME__', $wheelName).Replace('__USE_BUNDLED_WHEEL__', $wheelFlag)
[System.IO.File]::WriteAllText($checkmlGeneratedFile, $checkmlScriptContent, [System.Text.UTF8Encoding]::new($false))
try {
    Write-Host "Compiling CheckML with: $iscc"
    Invoke-InnoCompiler -Script $checkmlGeneratedFile -Installer $checkmlOutputFile
}
finally {
    Remove-Item -LiteralPath $checkmlGeneratedFile -Force -ErrorAction SilentlyContinue
}
if (-not (Test-Path -LiteralPath $checkmlOutputFile)) {
    throw "Compilation finished but the CheckML installer was not found: $checkmlOutputFile"
}
Write-Host "Installer created successfully: $checkmlOutputFile"
