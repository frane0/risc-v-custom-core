param(
    [string]$ModelSimBin = "C:\altera\13.0sp1\modelsim_ase\win32aloem"
)

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $PSScriptRoot
$vsim = Join-Path $ModelSimBin "vsim.exe"

if (-not (Test-Path $vsim)) {
    throw "ModelSim executable was not found at: $vsim"
}

Push-Location $projectRoot
try {
    & $vsim -c -do "sim/run.do"
    if ($LASTEXITCODE -ne 0) {
        throw "RV32 regression failed with exit code $LASTEXITCODE"
    }

    & $vsim -c -do "sim/run_soc.do"
    if ($LASTEXITCODE -ne 0) {
        throw "SoC regression failed with exit code $LASTEXITCODE"
    }
}
finally {
    Pop-Location
}
