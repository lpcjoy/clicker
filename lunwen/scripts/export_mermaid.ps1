param(
    [string]$Format = "png"
)

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$figuresDir = Join-Path $root "figures"
$exportDir = Join-Path $figuresDir "export"

New-Item -ItemType Directory -Force -Path $exportDir | Out-Null

$files = @(
    "系统总体架构图.mmd",
    "事项治理流程图.mmd",
    "代表递进流程图.mmd",
    "合约关系图.mmd",
    "前端模块图.mmd"
)

foreach ($file in $files) {
    $input = Join-Path $figuresDir $file
    $name = [System.IO.Path]::GetFileNameWithoutExtension($file)
    $output = Join-Path $exportDir "$name.$Format"

    npx.cmd -y @mermaid-js/mermaid-cli `
        -i $input `
        -o $output `
        -e $Format `
        -t default `
        -b white `
        -w 1600 `
        -H 1000
}

Write-Output "Exported mermaid figures to: $exportDir"
