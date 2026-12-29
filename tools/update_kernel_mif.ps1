# Refresh RAM initialization and rebuild the SOF without a full map/fit.
# Usage:
#   powershell -ExecutionPolicy Bypass -File tools\update_kernel_mif.ps1 -Platform custom_core
#   powershell -ExecutionPolicy Bypass -File tools\update_kernel_mif.ps1 -Platform neorv32
#
# Board RAM is loaded from a $readmemh .hex. Quartus --update_mif expects
# Intel HEX or MIF, so this script writes the compiled hdl.mif directly.

param(
    [ValidateSet("custom_core", "neorv32")]
    [string]$Platform = "custom_core",
    [switch]$FullCompile
)

$ErrorActionPreference = "Stop"
$QuartusBin = "C:\altera\13.0sp1\quartus\bin"
$Root = Split-Path -Parent $PSScriptRoot

if ($Platform -eq "custom_core") {
    $Project = "RISC-V_Custom_Core"
    $Hex = Join-Path $Root "programs\kernel.hex"
} else {
    $Project = "NEORV32_Custom_SoC"
    $Hex = Join-Path $Root "programs\neorv32_kernel.hex"
}

$Asm = Join-Path $QuartusBin "quartus_asm.exe"
$Sh = Join-Path $QuartusBin "quartus_sh.exe"

function Invoke-FullCompile {
    Write-Host "Full compile $Project"
    & $Sh --flow compile $Project
    if ($LASTEXITCODE -ne 0) {
        throw "Quartus compile failed"
    }
}

function Write-HdlMif([string]$HexPath, [string]$MifPath) {
    $words = Get-Content -Path $HexPath | Where-Object { $_.Trim() -ne "" }
    if ($words.Count -ne 8192) {
        throw "Expected 8192 words in $HexPath, found $($words.Count)"
    }
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add("-- generated from $HexPath")
    $lines.Add("WIDTH=32;")
    $lines.Add("DEPTH=8192;")
    $lines.Add("ADDRESS_RADIX=UNS;")
    $lines.Add("DATA_RADIX=HEX;")
    $lines.Add("CONTENT BEGIN")
    for ($i = 0; $i -lt 8192; $i++) {
        $lines.Add("$i : $($words[$i].Trim());")
    }
    $lines.Add("END;")
    [System.IO.File]::WriteAllLines($MifPath, $lines)
}

Push-Location $Root
try {
    if ($FullCompile -or -not (Test-Path $Hex)) {
        Invoke-FullCompile
        Write-Host "SOF ready for $Project"
        return
    }

    $mifs = @(Get-ChildItem -Path (Join-Path $Root "db") -Filter "$Project.ram0_soc_ram*.hdl.mif" -ErrorAction SilentlyContinue)
    if ($mifs.Count -eq 0) {
        Write-Host "No compiled RAM MIF found"
        Invoke-FullCompile
        Write-Host "SOF ready for $Project"
        return
    }

    foreach ($mif in $mifs) {
        Write-Host "Writing $($mif.FullName)"
        Write-HdlMif $Hex $mif.FullName
    }

    & $Asm $Project
    if ($LASTEXITCODE -ne 0) {
        Invoke-FullCompile
    }
    Write-Host "SOF ready for $Project"
} finally {
    Pop-Location
}
