$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$gcc = "riscv-none-elf-gcc"
$objcopy = "riscv-none-elf-objcopy"
$elf = "programs/i2c_demo.elf"
$bin = "programs/i2c_demo.bin"
$hex = "programs/i2c_demo.hex"

& $gcc -march=rv32im_zicsr_zicntr -mabi=ilp32 -nostdlib -ffreestanding -O2 `
    -T programs/i2c_demo.ld `
    programs/i2c_demo_start.S programs/i2c_demo.c `
    -o $elf
if ($LASTEXITCODE -ne 0) { throw "compile failed" }

& $objcopy -O binary $elf $bin
if ($LASTEXITCODE -ne 0) { throw "objcopy failed" }

python programs/bin_to_hex.py $bin $hex
if ($LASTEXITCODE -ne 0) { throw "hex conversion failed" }

Remove-Item $elf, $bin -ErrorAction SilentlyContinue
Write-Output "Wrote $hex"
