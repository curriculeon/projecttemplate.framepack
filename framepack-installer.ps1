Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Has-Cmd($name) { [bool](Get-Command $name -ErrorAction SilentlyContinue) }

function Ensure-Choco {
  if (-not (Has-Cmd "choco")) { throw "Chocolatey (choco) not found. Install Chocolatey first." }
}

function Refresh-Env {
  if (Has-Cmd "refreshenv") { refreshenv | Out-Null }
}

function Ensure-Conda {
  Refresh-Env

  # 1) Try explicit known install location first
  $fallback = "C:\tools\anaconda3\Scripts\conda.exe"
  if (Test-Path $fallback) { return $fallback }

  # 2) Try to resolve from PATH
  $cmd = Get-Command conda.exe -ErrorAction SilentlyContinue
  if ($cmd -and $cmd.Path -and (Test-Path $cmd.Path)) { return $cmd.Path }

  $cmd2 = Get-Command conda -ErrorAction SilentlyContinue
  if ($cmd2 -and $cmd2.Path -and (Test-Path $cmd2.Path)) { return $cmd2.Path }

  # 3) Install via chocolatey if still missing
  Ensure-Choco
  Write-Host "Installing Anaconda3 via Chocolatey..." -ForegroundColor Yellow
  choco install -y anaconda3
  Refresh-Env

  if (Test-Path $fallback) { return $fallback }

  $cmd3 = Get-Command conda.exe -ErrorAction SilentlyContinue
  if ($cmd3 -and $cmd3.Path -and (Test-Path $cmd3.Path)) { return $cmd3.Path }

  throw "Conda still not found. Restart PowerShell and rerun."
}

function Accept-TOS($condaPath) {
  $channels = @(
    "https://repo.anaconda.com/pkgs/main",
    "https://repo.anaconda.com/pkgs/r",
    "https://repo.anaconda.com/pkgs/msys2"
  )
  foreach ($c in $channels) {
    try { & $condaPath tos accept --override-channels --channel $c | Out-Null } catch {}
  }
}

Write-Host "NOTE: Ensure Windows pagefile is System-managed or >=64GB (then reboot if you changed it)." -ForegroundColor Cyan

$conda = Ensure-Conda
Write-Host "Conda exe: $conda" -ForegroundColor Cyan
if (-not (Test-Path $conda)) { throw "conda.exe not found at: $conda" }

Accept-TOS $conda

# Derive Anaconda root from conda.exe path
$condaScriptsDir = Split-Path $conda -Parent                # ...\anaconda3\Scripts
$condaRoot       = Split-Path $condaScriptsDir -Parent      # ...\anaconda3

$envName   = "FramePack"
$envPython = Join-Path $condaRoot "envs\$envName\python.exe"

# Create env if missing (Python 3.10)
$envList = (& $conda env list) -join "`n"
if ($envList -notmatch "(\s|^)$envName(\s|$)") {
  Write-Host "Creating conda env '$envName' (python=3.10)..." -ForegroundColor Yellow
  & $conda create -n $envName python=3.10 -y
}

if (-not (Test-Path $envPython)) {
  throw "Env python not found at: $envPython"
}

Write-Host "Env python: $envPython" -ForegroundColor Cyan
& $envPython -V

# Repo
# Use 'target' as the parent directory for the cloned FramePack repo
$root    = Join-Path $PWD "target"
$repoDir = Join-Path $root "FramePack"
New-Item -ItemType Directory -Force -Path $root | Out-Null
Set-Location $root

if (-not (Test-Path $repoDir)) {
  Write-Host "Cloning FramePack..." -ForegroundColor Yellow
  git clone https://github.com/lllyasviel/FramePack.git
} else {
  Write-Host "FramePack repo already exists. Pulling latest..." -ForegroundColor Yellow
  Set-Location $repoDir
  git pull
  Set-Location $root
}
Set-Location $repoDir

# Ensure conda-forge + sentencepiece (prebuilt)
Write-Host "Installing sentencepiece via conda-forge (env)..." -ForegroundColor Yellow
& $conda config --env --add channels conda-forge | Out-Null
& $conda config --env --set channel_priority strict | Out-Null
& $conda install -n $envName -y sentencepiece

# Upgrade pip inside env
Write-Host "Upgrading pip (env)..." -ForegroundColor Yellow
& $envPython -m pip install --upgrade pip

# PyTorch cu126 inside env
Write-Host "Installing PyTorch cu126 (env)..." -ForegroundColor Yellow
& $envPython -m pip install torch torchvision torchaudio --index-url https://download.pytorch.org/whl/cu126

# Requirements without sentencepiece (avoid Windows source build)
Write-Host "Installing requirements (env) without sentencepiece..." -ForegroundColor Yellow
$reqLines = Get-Content ".\requirements.txt" | Where-Object { $_ -notmatch '^\s*sentencepiece\s*==' }
$reqPath  = Join-Path $PWD "requirements.no-sentencepiece.txt"
$reqLines | Set-Content -Encoding ascii $reqPath
& $envPython -m pip install -r $reqPath

# xformers (optional but recommended)
Write-Host "Installing xformers (env)..." -ForegroundColor Yellow
& $envPython -m pip install xformers

# Sanity checks
Write-Host "Sanity: gradio import (env)..." -ForegroundColor Yellow
& $envPython -c "import gradio; print('gradio:', gradio.__version__)"

# Launch
Write-Host "Launching FramePack locally (env)..." -ForegroundColor Green
& $envPython demo_gradio.py --server 127.0.0.1 --inbrowser
