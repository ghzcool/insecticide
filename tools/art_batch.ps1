# Пакетная генерация концепт-артов по art/prompts/concepts.json.
#
#   .\tools\art_batch.ps1                 # все пункты, качество q6
#   .\tools\art_batch.ps1 -Quality q4     # быстро, черновик
#   .\tools\art_batch.ps1 -Only keyart,lab
#
param(
    [ValidateSet("q4", "q5", "q6", "q8")][string]$Quality = "q6",
    [string[]]$Only = @(),
    [int]$BaseSeed = 2000,
    [switch]$OffloadCpu
)

$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$spec = Get-Content (Join-Path $root "art\prompts\concepts.json") -Raw -Encoding utf8 | ConvertFrom-Json
$style = $spec.style
$negative = $spec.negative

foreach ($item in $spec.items) {
    if ($Only.Count -gt 0 -and $Only -notcontains $item.slug) { continue }
    $prompt = "$($item.prompt) $style"
    Write-Host "=== $($item.slug)  $($item.width)x$($item.height) x$($item.count)" -ForegroundColor Cyan
    & (Join-Path $PSScriptRoot "imggen.ps1") `
        -Prompt $prompt `
        -Negative $negative `
        -Slug $item.slug `
        -Width $item.width `
        -Height $item.height `
        -Count $item.count `
        -Seed $BaseSeed `
        -Quality $Quality
    $BaseSeed += 100
}
