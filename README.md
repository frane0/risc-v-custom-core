# Single-Cycle RV32 Core

Bu proje, Altera DE2 kartındaki Cyclone II `EP2C35F672C6` için yazılmış
Verilog-2001 bir RV32I referans çekirdeğidir. Çekirdek katı single-cycle
çalışır: instruction fetch, decode, execute, data-memory read ve write-back
aynı saat periyodunun combinational yolu üzerindedir. DE2'nin 50 MHz giriş
saati Cyclone II PLL ile 25 MHz çekirdek saatine dönüştürülür.

Bu sürüm daha sonra geliştirilecek 5-aşamalı pipeline çekirdeğinin davranış
referansı olarak tasarlanmıştır.

## Desteklenen ISA

Çekirdek aşağıdaki RV32I komutlarını destekler:

- Upper immediate: `LUI`, `AUIPC`
- Jump: `JAL`, `JALR`
- Branch: `BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU`
- Load: `LB`, `LH`, `LW`, `LBU`, `LHU`
- Store: `SB`, `SH`, `SW`
- Immediate ALU: `ADDI`, `SLTI`, `SLTIU`, `XORI`, `ORI`, `ANDI`,
  `SLLI`, `SRLI`, `SRAI`
- Register ALU: `ADD`, `SUB`, `SLL`, `SLT`, `SLTU`, `XOR`, `SRL`,
  `SRA`, `OR`, `AND`
- Environment: `FENCE`, `ECALL`, `EBREAK`

`FENCE`, tek çekirdekli ve strongly ordered yerel bellek modelinde no-op
olarak uygulanır. `FENCE.I` ve CSR komutları temel RV32I değil, sırasıyla
Zifencei ve Zicsr uzantıları oldukları için bu sürümün kapsamında değildir.

## Mimari

Ana modüller:

- `rtl/rv32_core.v`: PC, veri yolu, branch/jump, load/store ve trap kontrolü
- `rtl/rv32_decoder.v`: tam instruction doğrulaması ve kontrol sinyalleri
- `rtl/rv32_alu.v`: signed/unsigned ALU işlemleri
- `rtl/rv32_regfile.v`: iki asenkron okuma ve bir senkron yazma portu
- `rtl/rv32_imm_gen.v`: I/S/B/U/J immediate üretimi
- `rtl/simple_imem.v`, `rtl/simple_dmem.v`: küçük asenkron referans bellekleri
- `rtl/core_pll.v`: 50 MHz girişten 25 MHz çekirdek saati üreten ALTPLL
- `rtl/RISC_V_Custom_Core.v`: DE2 clock, reset, bellek ve LED bağlantıları

Register `x0`, hem okuma hem yazma tarafında donanımsal olarak sıfıra
sabitlenmiştir. Load/store birimi little-endian byte lane düzeni kullanır.

### Çekirdek bellek sözleşmesi

Instruction ve data read girişleri combinational olmalıdır. Data store işlemi
`data_write_strobe[3:0]` ile byte bazında belirtilir ve saat kenarında belleğe
yazılır. Bellekler erişim hatasını aynı çevrimde `*_access_fault` girişiyle
bildirir.

Bu sözleşme katı single-cycle model için seçilmiştir. Cyclone II M4K blokları
senkron okuma için optimize edildiğinden `simple_imem` ve `simple_dmem`
bellekleri M4K yerine logic element kullanabilir. Büyük programlar için bu
bellekleri büyütmeyin; pipeline sürümünde senkron M4K arayüzüne geçilmesi
planlanmaktadır.

### Trap sözleşmesi

İlk exception oluştuğunda çekirdek:

1. Hatalı instruction'ın register ve bellek yan etkilerini engeller.
2. `trap_valid`, `trap_cause`, `trap_pc` ve `trap_value` çıkışlarını kilitler.
3. Reset gelene kadar PC'yi durdurur.

Desteklenen cause değerleri:

- 0: instruction address misaligned
- 1: instruction access fault
- 2: illegal instruction
- 3: breakpoint
- 4: load address misaligned
- 5: load access fault
- 6: store address misaligned
- 7: store access fault
- 8: U-mode environment call

Bu basit execution environment privileged mode, trap handler ve CSR içermez.

### Retire trace

`trace_valid`, `trace_pc`, `trace_instruction`, `trace_rd_write`,
`trace_rd_address` ve `trace_rd_data` çıkışları başarıyla tamamlanan her
instruction'ı gösterir. Bu arayüz ileride single-cycle ve pipeline
çekirdeklerini instruction bazında karşılaştırmak için kullanılacaktır.

## ModelSim doğrulaması

Quartus 13.0 SP1 ile gelen ModelSim-Altera varsayılan olarak şu konumda
beklenir:

```text
C:\altera\13.0sp1\modelsim_ase\win32aloem
```

PowerShell'i proje kökünde açıp regresyonu çalıştırın:

```powershell
powershell -ExecutionPolicy Bypass -File .\sim\run_tests.ps1
```

ModelSim farklı bir dizindeyse:

```powershell
.\sim\run_tests.ps1 -ModelSimBin "C:\path\to\modelsim\win32aloem"
```

Testbench haricî assembler gerektirmez. Instruction encoding fonksiyonlarıyla
ALU, upper-immediate, branch, jump, tüm load/store genişlikleri, byte lane'ler,
sign extension, `x0` ve trap nedenlerini kontrol eder. Başarılı sonuç:

```text
PASS: all RV32 single-cycle tests passed
Regression passed
```

Bir kontrol başarısız olursa script sıfırdan farklı çıkış koduyla kapanır.

## Quartus sentezi

1. Quartus II 13.0 SP1 içinde `RISC-V_Custom_Core.qpf` dosyasını açın.
2. `Processing > Start Compilation` seçeneğini çalıştırın.
3. Compilation Report içinde latch ve combinational-loop uyarısı olmadığını
   kontrol edin.
4. `TimeQuest Timing Analyzer > Slow 1200mV 85C Model > Fmax Summary`
   raporundan çekirdeğin maksimum frekansını ve Setup Summary sonucunu kontrol
   edin. PLL tarafından üretilen çekirdek clock'u 25 MHz görünmeli ve en kötü
   setup slack sıfır veya pozitif olmalıdır.
5. Timing kapanıyorsa üretilen
   `output_files/RISC-V_Custom_Core.sof` dosyasını Programmer ile karta yükleyin.

İlk doğrudan 50 MHz derlemesinde Fmax 47.24 MHz ve worst-case setup slack
-1.168 ns ölçülmüştür. Bu nedenle kart üst seviye tasarımı 25 MHz PLL çıkışını
kullanır; 50 MHz yalnızca PLL referans girişidir.

## DE2 smoke testi

`programs/smoke.hex` şu işlemleri yapar:

1. `x1 = 0x00001000`
2. `x2 = 1`
3. `0x00001000` adresine `1` yazar
4. Sonsuz `JAL` döngüsüne girer

Kart programlandıktan sonra `KEY[0]` düğmesine basıp bırakın.

- `LEDR[0]`: smoke test pass
- `LEDR[1]`: trap oluştu
- `LEDR[2]`: host adresine beklenmeyen değer yazıldı
- `LEDR[17:3]`: instruction adresinin `PC[16:2]` bölümü
- `LEDG[0]`: trap durumu
- `LEDG[1]`: reset bırakıldı
- `LEDG[8:2]`: trap cause değerinin alt 7 biti

Normal durumda `LEDR[0]` yanmalı, `LEDR[1]` ve `LEDR[2]` sönük kalmalıdır.

## Doğrulama durumu

ModelSim RV32I regresyonu 26 Kasım 2026 tarihinde hatasız geçmiştir. İlk
Quartus derlemesi 50 MHz'de sentez/fitter/assembler aşamalarını tamamlamış,
ancak Fmax 47.24 MHz olduğu için timing kapanmamıştır. Bu sonuç üzerine 25 MHz
PLL, güvenli unused-pin ayarı ve tamamlanmış timing constraint'leri eklenmiştir.
Güncel Quartus derlemesi ve fiziksel DE2 smoke testi kullanıcı tarafından
yeniden çalıştırılmalıdır.
