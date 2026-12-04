# Генерация изображений локально через stable-diffusion.cpp + Z-Image-Turbo.
#
#   .\tools\imggen.ps1 -Prompt "..." -Slug corridor -Count 3
#   .\tools\imggen.ps1 -Prompt "..." -Slug hud -Width 1600 -Height 900 -Seed 42
#
# Модели: C:\fun\ai-world\z-image-cpp\models (переопределяется через $env:ZIMAGE_HOME)

param(
    [Parameter(Mandatory = $true)][string]$Prompt,
    [string]$Slug = "img",
    [int]$Seed = -1,
    [int]$Width = 1024,
    [int]$Height = 1024,
    [int]$Steps = 9,
    [double]$Cfg = 1.0,
    [string]$Negative = "text, watermark, signature, low quality, blurry, deformed",
    [ValidateSet("q4", "q5", "q6", "q8")][string]$Quality = "q6",
    [int]$Count = 1,
    [switch]$OffloadCpu,
    [switch]$NoOffloadCpu,
    [string]$Init = "",
    [double]$Strength = 0.6,
    [string]$OutDir = ""
)

$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$zhome = if ($env:ZIMAGE_HOME) { $env:ZIMAGE_HOME } else { "C:\fun\ai-world\z-image-cpp" }
$cli = Join-Path $zhome "sdcpp\sd-cli.exe"
if (-not (Test-Path $cli)) { throw "Не найден sd-cli.exe: $cli" }

$modelFile = @{
    q4 = "z_image_turbo-Q4_K_S.gguf"
    q5 = "z_image_turbo-Q5_0.gguf"
    q6 = "z_image_turbo-Q6_K.gguf"
    q8 = "z_image_turbo-Q8_0.gguf"
}[$Quality]
$model = Join-Path $zhome "models\$modelFile"
if (-not (Test-Path $model)) {
    throw "Нет модели $modelFile. Скачать: https://huggingface.co/leejet/Z-Image-Turbo-GGUF"
}

$llm = Join-Path $zhome "models\Qwen3-4B-Instruct-2507-Q4_K_S.gguf"
$vae = Join-Path $zhome "models\ae.safetensors"

if (-not $OutDir) { $OutDir = Join-Path $root "art\gen" }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

if ($Seed -lt 0) { $Seed = Get-Random -Minimum 1 -Maximum 2147483646 }

$results = @()
for ($i = 0; $i -lt $Count; $i++) {
    $s = $Seed + $i
    $out = Join-Path $OutDir ("{0}_{1}.png" -f $Slug, $s)
    $args = @(
        "--diffusion-model", $model,
        "--llm", $llm,
        "--vae", $vae,
        "--prompt", $Prompt,
        "--negative-prompt", $Negative,
        "--sampling-method", "res_multistep",
        "--scheduler", "simple",
        "--steps", "$Steps",
        "--cfg-scale", "$Cfg",
        "--width", "$Width",
        "--height", "$Height",
        "--seed", "$s",
        "-o", $out,
        "--rng", "cuda",
        "--sampler-rng", "cuda",
        "--fa",
        "--vae-tiling"
    )
    # На 10 ГБ с занятой видеопамятью веса иначе уезжают в общую память Windows
    # и генерация замедляется в разы. Offload держит веса в RAM и стримит их.
    if (-not $NoOffloadCpu) { $args += "--offload-to-cpu" }
    if ($Init) {
        $initPath = (Resolve-Path $Init).Path
        $args += @("--init-img", $initPath, "--strength", "$Strength")
    }
    if ($OffloadCpu) { Write-Host "(offload уже включён по умолчанию)" }

    $sw = [Diagnostics.Stopwatch]::StartNew()
    Push-Location (Join-Path $zhome "sdcpp")
    try {
        & $cli @args 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "sd-cli вернул код $LASTEXITCODE" }
    } finally { Pop-Location }
    $sw.Stop()

    if (-not (Test-Path $out)) { throw "Файл не создан: $out" }
    $kb = [math]::Round((Get-Item $out).Length / 1KB)
    $results += [pscustomobject]@{ File = $out; Seed = $s; Seconds = [math]::Round($sw.Elapsed.TotalSeconds, 1); KB = $kb }
}

$results | Format-Table -AutoSize
$results | ConvertTo-Json -Depth 3 | Set-Content -Encoding utf8 (Join-Path $OutDir "$Slug.json")
