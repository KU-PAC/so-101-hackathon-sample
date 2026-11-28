# Run with Windows PowerShell 5.1+ or PowerShell 7 on Windows x64.
[CmdletBinding()]
param([switch]$CheckOnly)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Invoke-Checked {
    param([string]$Executable, [string[]]$Arguments)
    & $Executable @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Executable failed (exit $LASTEXITCODE)."
    }
}

try {
    if ($env:OS -ne 'Windows_NT') { throw 'Run this script on Windows. For WSL2, use setup_linux.sh.' }
    if ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64') { throw 'Use Windows x64 and a 64-bit PowerShell.' }
    $projectDir = Split-Path -Parent $PSScriptRoot
    $venvDir = Join-Path $projectDir '.venv-lerobot'
    if ($env:LEROBOT_VENV_DIR) { $venvDir = $env:LEROBOT_VENV_DIR }
    $sourceDir = Join-Path $projectDir 'lerobot'
    if ($env:LEROBOT_SOURCE_DIR) { $sourceDir = $env:LEROBOT_SOURCE_DIR }
    # Resolve relative overrides against the project, independent of the calling directory.
    if (-not [IO.Path]::IsPathRooted($venvDir)) { $venvDir = Join-Path $projectDir $venvDir }
    if (-not [IO.Path]::IsPathRooted($sourceDir)) { $sourceDir = Join-Path $projectDir $sourceDir }
    $pythonBin = Join-Path $venvDir 'Scripts\python.exe'
    if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) {
        throw 'Install a shared FFmpeg build and add its bin directory (ffmpeg.exe AND avcodec-*.dll etc.) to PATH. See README.md.'
    }
    if (-not $CheckOnly) {
        $uvCommand = Get-Command uv -ErrorAction SilentlyContinue
        $uvBin = Join-Path $projectDir '.tools\uv\uv.exe'
        if ($uvCommand) {
            $uvBin = $uvCommand.Source
        } elseif (-not (Test-Path -LiteralPath $uvBin)) {
            $oldUnmanaged = $env:UV_UNMANAGED_INSTALL
            try {
                $env:UV_UNMANAGED_INSTALL = Split-Path -Parent $uvBin
                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
                Invoke-Expression (Invoke-RestMethod https://astral.sh/uv/install.ps1)
            } finally {
                $env:UV_UNMANAGED_INSTALL = $oldUnmanaged
            }
            if (-not (Test-Path -LiteralPath $uvBin)) { throw 'uv installation failed.' }
        }
        Invoke-Checked $uvBin @('--version')
        if (-not (Test-Path -LiteralPath $sourceDir)) {
            if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw 'Install Git for Windows first.' }
            Invoke-Checked 'git' @('clone', '--depth', '1', 'https://github.com/huggingface/lerobot.git', $sourceDir)
        }
        if (-not (Test-Path -LiteralPath (Join-Path $sourceDir 'pyproject.toml'))) { throw "Not a LeRobot source directory: $sourceDir" }
        Invoke-Checked $uvBin @('python', 'install', '--no-bin', '--no-registry', '3.12')
        if (-not (Test-Path -LiteralPath $venvDir)) {
            Invoke-Checked $uvBin @('venv', '--python', '3.12', $venvDir)
        }
        Invoke-Checked $pythonBin @('-c', "import sys; assert sys.version_info[:2] == (3, 12), 'Use a Python 3.12 venv or a new LEROBOT_VENV_DIR'")
        Invoke-Checked $uvBin @('--no-config', 'pip', 'install', '--python', $pythonBin,
            '--torch-backend=auto', '--reinstall-package', 'torch', '--reinstall-package', 'torchvision',
            'torch>=2.11,<2.16', 'torchvision>=0.26,<0.30')
        Invoke-Checked $uvBin @('--no-config', 'pip', 'install', '--python', $pythonBin,
            '--index-url', 'https://download.pytorch.org/whl/cpu',
            '--reinstall-package', 'torchcodec', 'torchcodec>=0.12,<0.18')
        Invoke-Checked $uvBin @('--no-config', 'pip', 'install', '--python', $pythonBin,
            '-e', "$sourceDir[core_scripts,feetech]", 'torch>=2.11,<2.16', 'torchcodec>=0.12,<0.18')
        Invoke-Checked $uvBin @('--no-config', 'pip', 'check', '--python', $pythonBin)
    }
    Invoke-Checked $pythonBin @((Join-Path $PSScriptRoot 'check_lerobot.py'))
    Write-Host "`nReady. Activate with:"
    Write-Host "  & `"$venvDir\Scripts\Activate.ps1`""
} catch {
    Write-Error $_ -ErrorAction Continue
    exit 1
}
