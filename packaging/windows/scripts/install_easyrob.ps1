param(
    [Parameter(Mandatory = $true)]
    [string]$InstallDir,

    [Parameter(Mandatory = $true)]
    [string]$MicromambaInstaller,

    [Parameter(Mandatory = $true)]
    [string]$EnvFile,

    [Parameter(Mandatory = $true)]
    [string]$ExpectedVersion,

    [Parameter(Mandatory = $true)]
    [string]$RuntimeValidator,

    [string]$RobertWheel,

    [Parameter(Mandatory = $true)]
    [string]$StateDir
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$installRoot = [System.IO.Path]::GetFullPath($InstallDir)
$micromambaDir = Join-Path $installRoot 'micromamba'
$logsDir = Join-Path $installRoot 'logs'
$micromambaExe = Join-Path $micromambaDir 'micromamba.exe'
$mambaRootPrefix = Join-Path $micromambaDir 'root'
$envPrefix = Join-Path $micromambaDir 'envs\easyrob'
$envPython = Join-Path $envPrefix 'python.exe'
$envPythonw = Join-Path $envPrefix 'pythonw.exe'
$easyrobExe = Join-Path $envPrefix 'Scripts\easyrob.exe'
$sharedEnvFile = Join-Path $StateDir 'env.yaml'

$phaseFile = Join-Path $StateDir 'phase.txt'
$successFile = Join-Path $StateDir 'success.flag'
$failureFile = Join-Path $StateDir 'failure.txt'
$script:lastProcessExitCode = -1
$script:phaseDurations = [ordered]@{}
$script:installStartedAt = Get-Date
$script:utf8Encoding = New-Object System.Text.UTF8Encoding($false)
$maxEnvironmentCreateAttempts = 3

function Format-Duration {
    param(
        [Parameter(Mandatory = $true)]
        [TimeSpan]$Duration
    )

    return ('{0:hh\:mm\:ss}' -f $Duration)
}

function Write-LogSummary {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Status,

        [string]$FailureMessage = ''
    )

    $summaryFile = Join-Path $logsDir 'installer-summary.log'
    $completedAt = Get-Date
    $totalDuration = $completedAt - $script:installStartedAt
    $lines = New-Object System.Collections.Generic.List[string]

    $lines.Add("Status: $Status")
    $lines.Add("Started: $($script:installStartedAt.ToString('yyyy-MM-dd HH:mm:ss'))")
    $lines.Add("Completed: $($completedAt.ToString('yyyy-MM-dd HH:mm:ss'))")
    $lines.Add("Total duration: $(Format-Duration -Duration $totalDuration)")

    if ($FailureMessage) {
        $lines.Add("Failure: $FailureMessage")
    }

    if ($script:phaseDurations.Count -gt 0) {
        $lines.Add('')
        $lines.Add('Phase durations:')
        foreach ($entry in $script:phaseDurations.GetEnumerator()) {
            $lines.Add("- $($entry.Key): $(Format-Duration -Duration $entry.Value)")
        }
    }

    [System.IO.File]::WriteAllLines($summaryFile, $lines)
}

function Append-PhaseFooter {
    param(
        [Parameter(Mandatory = $true)]
        [string]$LogBaseName,

        [Parameter(Mandatory = $true)]
        [TimeSpan]$Duration,

        [Parameter(Mandatory = $true)]
        [int]$ExitCode
    )

    $stdoutLog = Join-Path $logsDir "$LogBaseName.log"
    $footer = @(
        '',
        '--- EasyRob timing summary ---',
        "Phase duration: $(Format-Duration -Duration $Duration)",
        "Exit code: $ExitCode"
    )

    Add-Content -LiteralPath $stdoutLog -Value $footer -Encoding UTF8
}

function Normalize-LogText {
    param(
        [AllowEmptyString()]
        [string]$Text
    )

    if ($null -eq $Text) {
        return ''
    }

    $normalized = $Text -replace '\x1b\[[0-9;?]*[ -/]*[@-~]', ''
    $normalized = $normalized -replace '\x08', ''
    $normalized = $normalized -replace "`r(?!`n)", "`r`n"
    return $normalized
}

function Remove-PrivateRuntime {
    if (Test-Path -LiteralPath $micromambaDir) {
        Remove-Item -LiteralPath $micromambaDir -Recurse -Force
    }
}

function Invoke-LoggedProcess {
    param(
        [string]$FilePath,
        [string]$Arguments,
        [string]$LogBaseName,

        [bool]$AppendLogs = $false,

        [int]$TimeoutSeconds = 1800
    )

    $stdoutLog = Join-Path $logsDir "$LogBaseName.log"
    $stderrLog = Join-Path $logsDir "$LogBaseName-error.log"
    $startedAt = Get-Date

    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = $FilePath
    $startInfo.Arguments = $Arguments
    $startInfo.WorkingDirectory = $installRoot
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    $startInfo.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $startInfo.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $startInfo.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $startInfo.Environment['PYTHONUTF8'] = '1'
    $startInfo.Environment['PYTHONIOENCODING'] = 'utf-8'
    $startInfo.Environment['PYTHONNOUSERSITE'] = '1'
    $startInfo.Environment['PIP_DISABLE_PIP_VERSION_CHECK'] = '1'
    $startInfo.Environment['MAMBA_ROOT_PREFIX'] = $mambaRootPrefix

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $startInfo
    try {
        if (-not $process.Start()) {
            throw "Could not start $FilePath."
        }

        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try { $process.Kill() } catch [System.InvalidOperationException] {}
            throw "The $LogBaseName command timed out after $TimeoutSeconds seconds."
        }

        # Descendants can keep redirected output open after the command exits.
        $outputTasks = [System.Threading.Tasks.Task[]]@($stdoutTask, $stderrTask)
        if (-not [System.Threading.Tasks.Task]::WaitAll($outputTasks, 5000)) {
            throw "Reading output from the $LogBaseName command timed out."
        }
        $stdout = $stdoutTask.GetAwaiter().GetResult()
        $stderr = $stderrTask.GetAwaiter().GetResult()
        $script:lastProcessExitCode = [int]$process.ExitCode
    }
    finally {
        $process.Dispose()
    }

    $stdout = Normalize-LogText -Text $stdout
    $stderr = Normalize-LogText -Text $stderr
    if ($AppendLogs) {
        Add-Content -LiteralPath $stdoutLog -Value $stdout -Encoding UTF8
        Add-Content -LiteralPath $stderrLog -Value $stderr -Encoding UTF8
    }
    else {
        [System.IO.File]::WriteAllText($stdoutLog, $stdout, $script:utf8Encoding)
        [System.IO.File]::WriteAllText($stderrLog, $stderr, $script:utf8Encoding)
    }

    $duration = (Get-Date) - $startedAt
    $script:phaseDurations[$LogBaseName] = $duration
    Append-PhaseFooter -LogBaseName $LogBaseName -Duration $duration -ExitCode $script:lastProcessExitCode
}

function Copy-EnvironmentFile {
    Copy-Item -LiteralPath $EnvFile -Destination $sharedEnvFile -Force
}

function Invoke-EnvironmentCreateWithRetry {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Arguments
    )

    for ($attempt = 1; $attempt -le $maxEnvironmentCreateAttempts; $attempt++) {
        if ($attempt -gt 1) {
            $delaySeconds = 5 * ($attempt - 1)
            Add-Content -LiteralPath (Join-Path $logsDir 'conda-environment.log') `
                -Value "Retrying environment creation: attempt $attempt of $maxEnvironmentCreateAttempts after $delaySeconds seconds." `
                -Encoding UTF8
            Start-Sleep -Seconds (5 * ($attempt - 1))
        }

        Invoke-LoggedProcess `
            -FilePath $micromambaExe `
            -Arguments $Arguments `
            -LogBaseName 'conda-environment' `
            -AppendLogs ($attempt -gt 1)
        if ($script:lastProcessExitCode -eq 0) {
            return
        }
    }

    throw "Conda environment creation failed after $maxEnvironmentCreateAttempts attempts with exit code $script:lastProcessExitCode."
}

try {
    $validationStartedAt = $null
    New-Item -ItemType Directory -Path $StateDir -Force | Out-Null

    Remove-PrivateRuntime
    if (Test-Path -LiteralPath $logsDir) {
        Remove-Item -LiteralPath $logsDir -Recurse -Force
    }
    New-Item -ItemType Directory -Path $logsDir -Force | Out-Null
    Copy-EnvironmentFile

    Set-Content -LiteralPath $phaseFile -Value 'micromamba' -Encoding ASCII
    New-Item -ItemType Directory -Path $micromambaDir -Force | Out-Null
    Copy-Item -LiteralPath $MicromambaInstaller -Destination $micromambaExe -Force
    if (-not (Test-Path -LiteralPath $micromambaExe)) {
        throw 'Micromamba executable was not copied.'
    }

    Set-Content -LiteralPath $phaseFile -Value 'environment' -Encoding ASCII
    $quotedEnvFile = "`"$sharedEnvFile`""
    $quotedEnvPrefix = "`"$envPrefix`""
    $condaArgs = "create --prefix $quotedEnvPrefix --yes --file $quotedEnvFile"
    Invoke-EnvironmentCreateWithRetry -Arguments $condaArgs

    if ($RobertWheel) {
        if (-not (Test-Path -LiteralPath $RobertWheel -PathType Leaf)) {
            throw "Bundled ROBERT wheel is missing: $RobertWheel"
        }
        Set-Content -LiteralPath $phaseFile -Value 'robert' -Encoding ASCII
        Invoke-LoggedProcess `
            -FilePath $envPython `
            -Arguments "-m pip install --no-cache-dir `"$RobertWheel`"" `
            -LogBaseName 'robert-install'
        if ($script:lastProcessExitCode -ne 0) {
            throw "Installing bundled ROBERT failed with exit code $script:lastProcessExitCode."
        }
    }

    Set-Content -LiteralPath $phaseFile -Value 'validate' -Encoding ASCII
    $validationStartedAt = Get-Date
    if (-not (Test-Path -LiteralPath $envPython)) {
        throw 'Conda finished but python.exe is missing from the easyrob environment.'
    }
    if (-not (Test-Path -LiteralPath $envPythonw)) {
        throw 'Conda finished but pythonw.exe is missing from the easyrob environment.'
    }
    if (-not (Test-Path -LiteralPath $easyrobExe)) {
        throw 'ROBERT did not create the expected easyrob.exe entry point.'
    }
    Invoke-LoggedProcess `
        -FilePath $envPython `
        -Arguments "-I `"$RuntimeValidator`" `"$ExpectedVersion`" robert.gui_easyrob.easyrob_launcher" `
        -LogBaseName 'launcher-validation' `
        -TimeoutSeconds 120
    if ($script:lastProcessExitCode -ne 0) {
        throw "EasyRob could not validate ROBERT $ExpectedVersion or its GUI entry point. See launcher-validation-error.log."
    }

    $script:phaseDurations['validate'] = (Get-Date) - $validationStartedAt
    Write-LogSummary -Status 'success'
    Set-Content -LiteralPath $successFile -Value 'ok' -Encoding ASCII
    exit 0
}
catch {
    $message = $_.Exception.Message
    try {
        Write-LogSummary -Status 'failure' -FailureMessage $message
        Add-Content -LiteralPath (Join-Path $logsDir 'installer-error.log') `
            -Value $message -Encoding UTF8
    }
    catch {}

    try {
        Remove-PrivateRuntime
    }
    catch {
        $message += " Runtime cleanup failed: $($_.Exception.Message)"
    }

    [System.IO.File]::WriteAllText(
        $failureFile,
        $message,
        [System.Text.Encoding]::ASCII
    )
    exit 1
}
