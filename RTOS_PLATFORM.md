# RTOS Platform Kullanım Kılavuzu

Bu belge, bu depodaki özel RISC-V işlemci ve SoC üzerinde bir RTOS yazacak kişi (veya ajan) içindir. Yalnızca yazılımın görmesi gereken mimari, ayrıcalık, CSR, bellek haritası ve çevre birimi sözleşmesini anlatır.

Kaynak gerçek: RTL ve `rtl/include/*.vh`. Proje raporundaki bazı niyetler (örneğin harici SRAM/SDRAM) bu sürümde henüz yoktur; yazılım bu belgeye göre yazılmalıdır.

---

## 1. Platform özeti

| Özellik | Değer |
|---|---|
| ISA | RV32IM + Zicsr + Zicntr |
| ABI önerisi | `ilp32` |
| Derleyici `-march` | `rv32im_zicsr_zicntr` |
| Hart sayısı | 1 |
| Endian | Little-endian |
| Adres uzayı | 32-bit fiziksel; MMU / sanal bellek yok |
| Ayrıcalık | M ve U |
| PMP | 4 giriş, G=0 (4 bayt tanecik) |
| Saat | 24 074 074 Hz (`50e6 * 13 / 27`) |
| Reset PC | `0x0000_0000` |
| Reset `mtvec` | `0x0000_0000` |
| Kod/veri RAM | 32 KiB, `0x0000_0000`–`0x0000_7FFF` |
| Kart | Terasic DE2, Cyclone II |
| Reset düğmesi | `KEY[0]` (basılıyken reset) |

Tek çekirdek, tek hart, önbellek yok, DMA yok. Tüm bellek ve MMIO erişimleri program sırasına göre görünür.

Kart henüz gerçek donanımda doğrulanmamıştır. Program şu an sentez sırasında RAM’e gömülür (`INIT_FILE`); çalışan bir C yükleyici yoktur.

---

## 2. Komut kümesi

### 2.1 Desteklenenler

**RV32I:** `LUI`, `AUIPC`, `JAL`, `JALR`, tüm koşullu dallanmalar, `LB`/`LH`/`LW`/`LBU`/`LHU`, `SB`/`SH`/`SW`, tüm immediate ve register ALU işlemleri, `FENCE`, `ECALL`, `EBREAK`.

**M:** `MUL`, `MULH`, `MULHSU`, `MULHU`, `DIV`, `DIVU`, `REM`, `REMU`.

**Zicsr:** `CSRRW`, `CSRRS`, `CSRRC`, `CSRRWI`, `CSRRSI`, `CSRRCI`.

**Zicntr:** `cycle`/`cycleh`, `time`/`timeh`, `instret`/`instreth` (U modunda `mcounteren` ile açılır).

**Ayrıcalıklı:** `MRET`. Trap girişi ve MRET donanımda uygulanır.

`FENCE`, bu tek hart’lı ve sıralı bellek modelinde yasal bir no-op’tur. Bariyer olarak kullanılabilir; bellek görünürlüğünü değiştirmez.

`JALR` hedefinin bit 0’ını standart gibi sıfırlar. Sonuç hâlâ 4 bayta hizasızsa instruction-address-misaligned trap oluşur.

### 2.2 Desteklenmeyenler (illegal instruction)

Yazılım bunları üretmemelidir:

- C (sıkıştırılmış) komutlar; tüm komutlar 32-bit ve 4 bayta hizalı olmalıdır
- A (atomik) komutlar: `LR`/`SC`/`AMO*`
- F/D kayan nokta
- `FENCE.I` (Zifencei yok)
- `WFI`, `SRET`, `SFENCE.VMA` ve diğer S/H komutları
- Tanımsız opcode / funct alanları

Kritik bölgeler kesme kapatılarak korunmalıdır. `WFI` olmadığı için boşta bekleme döngüsü dönerek bekler.

### 2.3 Hizalama

- Komut adresi 4 bayta hizasızsa cause 0
- `LH`/`LHU`/`SH` adresi tekse cause 4 / 6
- `LW`/`SW` adresi 4’ün katı değilse cause 4 / 6
- Donanım hizasız erişimi tamamlamaz; trap üretir

Bayt erişimleri (`LB`/`SB`/`LBU`) herhangi bir adrese yapılabilir. UART yazmaçları 4 bayt aralıklıdır; her UART yazmacına hizalı `lw`/`sw` veya `lbu`/`sb` kullanın.

### 2.4 M bölme / çarpma sonuçları

RISC-V M belirtimine uyar:

| Durum | Bölüm | Kalan |
|---|---|---|
| Sıfıra bölme | `-1` (`0xFFFF_FFFF`) | bölünen |
| `DIV` taşması (`-2^31 / -1`) | `-2^31` | `0` |

Çarpma ve bölme diğer ALU işlemlerinden belirgin şekilde daha uzun sürer. Bölme onlarca saat çevrimi sürebilir. Kesme, o anda yürüyen komut (uzun bölme veya bekleyen bellek/MMIO erişimi) bitene kadar alınmaz. WCET hesabında bunu pay bırakın.

---

## 3. Ayrıcalık modeli

Yalnızca **Machine (M)** ve **User (U)** vardır. Supervisor, hypervisor, `medeleg`/`mideleg`, `satp` yoktur.

- Reset sonrası mod **M**’dir.
- Tüm trap ve kesmeler **M** moda girer; `mtvec` kullanılır.
- U’dan M’ye geçiş: `ECALL` (önerilen sistem çağrısı), diğer exception’lar veya bir makine kesmesi.
- M’den dönüş: `MRET`. Dönüş modu `mstatus.MPP`’dir.
- U modunda `MRET` illegal instruction’dır.
- U modunda makine CSR’larına erişim illegal’dır.

U görevleri PMP ile sınırlanır. Reset sonrası tüm PMP girişleri kapalıdır; U modunda her fetch, load ve store fault üretir. U’ya inmeden önce PMP açılmalıdır.

Önerilen RTOS yerleşimi:

- RTOS çekirdeği, trap/kesme işleyicisi, sürücüler: **M**
- Kullanıcı görevleri: **U** + görev başına PMP
- Sistem çağrısı: U’da `ECALL` → cause 8; işleyici `mepc+4` ile döner

---

## 4. Reset ve açılış

Reset bırakıldığında:

| Durum | Değer |
|---|---|
| PC | `0x0000_0000` |
| Ayrıcalık | M |
| `mtvec` | `0x0000_0000` |
| `mstatus.MIE` | 0 |
| `mstatus.MPIE` | 0 |
| `mstatus.MPP` | M |
| `mie` | 0 |
| `mepc`, `mcause`, `mtval`, `mscratch` | 0 |
| `mcycle`, `minstret` | 0 |
| `mcounteren` | 0 (U sayaç okuyamaz) |
| PMP | tüm girişler OFF, adresler 0 |
| `mtime` | 0 |
| `mtimecmp` | `0xFFFF_FFFF_FFFF_FFFF` (timer kesmesi yok) |
| IRQ enable / MSIP | 0 |
| GPIO çıkışları | 0 (`IMU_RESET_N = 1`; BNO055 reset’ten çıkmış başlar) |
| Encoder sayaçları / hata sayaçları | 0 |
| Encoder `irq_status` | 0 |

**Açılışta ilk iş `mtvec` yazmaktır.** Reset `mtvec` değeri reset PC ile aynıdır. Trap işleyicisi kurulmadan bir exception veya kesme oluşursa işlemci `0x0`’a döner.

Önerilen açılış sırası:

1. `mtvec` ← trap giriş adresi (doğrudan mod, 4 bayta hizalı)
2. `mscratch` ← M yığını / hart bağlamı
3. BSS, yığın, `gp` (kullanılıyorsa)
4. Kontrollü IMU açılışı isteniyorsa `gpio_out[31] ← 1` (BNO055’i reset’te tut)
5. Gerekirse PMP
6. Timer, UART, I2C, encoder (`irq_status` W1C ile temizle), IRQ denetleyicisi (UART, encoder ve I2C enable bitleri)
7. `mie` ve `mstatus.MIE`
8. İlk U görevine `MPP=U` + `MRET`, veya M’de RTOS ana döngüsü

RAM içeriği reset’te silinmez; sentezde yüklenen imaj durur. Yazılım `.data` kopyası ve `.bss` sıfırlamasını kendisi yapmalıdır. İmaj 8192 adet 32-bit kelimedir (`$readmemh`).

---

## 5. CSR listesi

CSR adresinin `[9:8]` alanı gereken ayrıcalığı verir: `00` U, `11` M. U, M CSR’sine dokunursa illegal instruction oluşur. `[11:10] == 11` olan CSR’ler salt okunurdur; yazma niyeti illegal’dır.

Zicsr yazma kuralları standarttır: `CSRRW`/`CSRRWI` her zaman yazar; `CSRRS`/`CSRRC` (ve immediate biçimleri) yalnızca `rs1`/`uimm` sıfır değilse yazar.

### 5.1 Makine bilgisi (salt okunur, hepsi 0)

| CSR | Adres | Değer |
|---|---|---|
| `mvendorid` | `0xF11` | 0 |
| `marchid` | `0xF12` | 0 |
| `mimpid` | `0xF13` | 0 |
| `mhartid` | `0xF14` | 0 |
| `misa` | `0x301` | `0x4010_1100` |
| `mstatush` | `0x310` | 0 |

`misa = 0x40101100` anlamı: MXL=1 (RV32), I, M, U. Yazılım `misa`’ya yazamaz.

### 5.2 Trap kurulumu ve işleme

| CSR | Adres | Erişim | Not |
|---|---|---|---|
| `mstatus` | `0x300` | RW, WARL | Yalnızca `MIE`, `MPIE`, `MPP` tutulur |
| `mie` | `0x304` | RW | Yalnızca bit 3, 7, 11 |
| `mtvec` | `0x305` | RW | Yalnızca doğrudan mod |
| `mcounteren` | `0x306` | RW | Yalnızca bit 2:0 (CY, TM, IR) |
| `mscratch` | `0x340` | RW | |
| `mepc` | `0x341` | RW | bit `[1:0]` her zaman 0 |
| `mcause` | `0x342` | RW | |
| `mtval` | `0x343` | RW | |
| `mip` | `0x344` | RO | bit 3/7/11 canlı girişlerden |

#### `mstatus` bitleri

| Bit | Ad | Anlam |
|---|---|---|
| 3 | `MIE` | M modunda makine kesmelerini açar |
| 7 | `MPIE` | Trap öncesi `MIE` |
| 12:11 | `MPP` | Dönüş ayrıcalığı: `11` = M, `00` = U |

Diğer `mstatus` bitleri 0 okunur. `MPP`’ye M veya U dışında bir değer yazılırsa U olur.

U modundayken makine kesmeleri `MIE=0` olsa da alınır. M modunda kesme için hem ilgili `mie` biti hem `mstatus.MIE` gerekir.

#### `mie` / `mip`

| Bit | Ad | Kaynak |
|---|---|---|
| 3 | MSI / MSIP | IRQ denetleyicisi `+0x8` bit 0 |
| 7 | MTI / MTIP | `mtime >= mtimecmp` |
| 11 | MEI / MEIP | IRQ denetleyicisi: `(pending & enable) != 0` |

`mip` yazılamaz. Bitler seviye duyarlıdır; kaynak temizlenene kadar 1 kalır.

#### `mtvec`

Yalnızca **doğrudan mod** vardır. Yazılan değerin `[1:0]` bitleri 0’lanır. Vektörlü mod (`MODE=1`) yoktur; tüm trap ve kesmeler aynı adrese gider. İşleyici `mcause` ile ayırır.

### 5.3 Sayaçlar

| CSR | Adres | Erişim |
|---|---|---|
| `mcycle` / `mcycleh` | `0xB00` / `0xB80` | M, RW |
| `minstret` / `minstreth` | `0xB02` / `0xB82` | M, RW |
| `cycle` / `cycleh` | `0xC00` / `0xC80` | RO takma ad |
| `time` / `timeh` | `0xC01` / `0xC81` | RO; platform `mtime` |
| `instret` / `instreth` | `0xC02` / `0xC82` | RO takma ad |
| `mcountinhibit` | `0x320` | M, RW; bit 0 = CY, bit 2 = IR |

- `mcycle` her saat çevriminde artar (`mcountinhibit.CY=0` iken).
- `minstret` başarıyla tamamlanan komutlarda artar. Trap üreten `ECALL`/`EBREAK`/fault sayılmaz.
- `time` CSR’si SoC `mtime` yazmacını okur; `rdtime` bunu kullanır. `mtime` MMIO’dan da okunabilir.
- `mcountinhibit.TM` 0 okunur; `time` bu CSR ile durdurulamaz. `mtime` MMIO’dan yazılarak değiştirilebilir.
- 64-bit okumada klasik `hi; lo; hi` döngüsü kullanın. `time` için `mtime` MMIO’sunu da aynı şekilde okuyun.
- `mcycle`/`minstret` yarısına yazmak yalnızca o yarıyı değiştirir; o çevrimdeki artış düşer.
- `mhpmcounter3–31`, `mhpmevent3–31`, `hpmcounter3–31` vardır, 0 okunur, yazma etkisizdir. U modunda `hpmcounter*` okumak her zaman illegal’dır.

U modunda `cycle`/`time`/`instret` okumak için `mcounteren` içindeki ilgili bit 1 olmalıdır. Aksi halde illegal instruction oluşur.

### 5.4 PMP CSR’leri

| CSR | Adres | Durum |
|---|---|---|
| `pmpcfg0` | `0x3A0` | giriş 0–3 yapılandırması |
| `pmpcfg1`–`pmpcfg15` | `0x3A1`–`0x3AF` | 0 okunur, yazma etkisiz |
| `pmpaddr0`–`pmpaddr3` | `0x3B0`–`0x3B3` | uygulanır |
| `pmpaddr4`–`pmpaddr63` | `0x3B4`–`0x3EF` | 0 okunur, yazma etkisiz |

PMP CSR’leri M ayrıcalığındadır.

---

## 6. Trap ve kesme sözleşmesi

### 6.1 Trap girişi

Bir trap alındığında donanım şunları yapar:

1. `mepc` ← trap üreten komutun PC’si (kesmede: henüz tamamlanmamış komut)
2. `mcause` ← cause
3. `mtval` ← aşağıdaki tablo
4. `mstatus.MPIE` ← `MIE`, `MIE` ← 0, `MPP` ← önceki mod
5. mod ← M
6. PC ← `mtvec`

İç içe kesme donanımda yoktur. İşleyici `MIE`’yi yeniden açmadıkça yeni kesme alınmaz. Exception, bekleyen kesmeden önce gelir.

### 6.2 `mcause` değerleri

Kesmelerde bit 31 = 1’dir.

| `mcause` | Olay | `mtval` |
|---|---|---|
| 0 | Instruction address misaligned | hedef adres (veya hizasız PC) |
| 1 | Instruction access fault | fault üreten PC |
| 2 | Illegal instruction | komut kelimesi |
| 3 | Breakpoint (`EBREAK`) | `EBREAK` PC’si |
| 4 | Load address misaligned | yük adresi |
| 5 | Load access fault | yük adresi |
| 6 | Store/AMO address misaligned | saklama adresi |
| 7 | Store/AMO access fault | saklama adresi |
| 8 | Environment call from U | 0 |
| 11 | Environment call from M | 0 |
| `0x8000_0003` | Machine software interrupt | 0 |
| `0x8000_0007` | Machine timer interrupt | 0 |
| `0x8000_000B` | Machine external interrupt | 0 |

Instruction access fault nedenleri: RAM dışı fetch, veya PMP’nin fetch’i reddetmesi.

Load/store access fault nedenleri: haritada olmayan adres, veya PMP’nin veri erişimini reddetmesi.

Kesme önceliği (aynı anda birden fazla bekliyorsa): **MEI > MSI > MTI**.

### 6.3 `MRET`

- mod ← `MPP`
- `MIE` ← `MPIE`
- `MPIE` ← 1
- `MPP` ← U
- PC ← `mepc`

Exception’dan sonra aynı komutu yeniden denemek için `mepc` olduğu gibi bırakılır. `ECALL`/`EBREAK` sonrası devam için yazılım `mepc += 4` yapmalıdır. Kesmede `mepc` zaten kesilen komutu gösterir; olduğu gibi dönülür.

### 6.4 Kesme kaynaklarını temizleme

| Kesme | Nasıl düşer |
|---|---|
| Timer (MTI) | `mtimecmp`’yi `mtime`’dan büyük bir değere çekmek |
| Software (MSI) | IRQ denetleyicisi `MSIP` bitini 0 yazmak |
| External (MEI) | IRQ `pending` içindeki kaynağa göre: UART’ta IIR/LSR/RBR ile nedeni gidermek; encoder’da sayaçları okuyup `irq_status` bitlerini W1C ile temizlemek; I2C’de komut yazmacına IACK yazmak |

Seviye kesme olduğu için kaynak duruyorsa `MRET` sonrası aynı kesme yeniden alınır.

### 6.5 Yazılım kesmesi ile görev geçişi

Tek hart’ta klasik yöntem:

1. `MSIP = 1` yaz
2. `MIE` açıkken M’de çalışılıyorsa kesme alınır
3. İşleyici bağlam değiştirir, `MSIP = 0` yazar, `MRET`

U görevi çalışırken `MIE` kapalı olsa da MSIP alınır.

---

## 7. PMP

4 giriş vardır. Adres eşleme modları: OFF, TOR, NA4, NAPOT. Tanecik 4 bayttır (G=0); NA4 kullanılabilir.

### 7.1 `pmpNcfg` baytı (`pmpcfg0` içinde)

```
  7    6:5    4:3    2    1    0
  L    00     A     X    W    R
```

| A | Mod |
|---|---|
| 0 | OFF |
| 1 | TOR |
| 2 | NA4 |
| 3 | NAPOT |

WARL kuralları:

- bit 6:5 her zaman 0 okunur
- `W=1` ve `R=0` yazılırsa `W` 0 yapılır (R=0, W=1 yasaktır)

### 7.2 `pmpaddrN`

Yazmaç, fiziksel adresin `[33:2]` bitlerini tutar. Yazılım `pmpaddrN = phys_addr >> 2` yazar.

- **TOR:** giriş *i*, `[pmpaddr_{i-1}, pmpaddr_i)` aralığını kapsar. Giriş 0 için alt sınır 0’dır. Üst sınır hariçtir.
- **NA4:** `pmpaddr` ile verilen 4 baytlık bölge.
- **NAPOT:** standart RISC-V kodlaması. `pmpaddr` içinde sondaki 1’ler boyutu seçer. `pmpaddr = 0xFFFF_FFFF` tüm 32-bit uzayı kapsar.

NAPOT, doğal hizalı ve boyutu 2’nin kuvveti olan bölgeler için:

```
pmpaddr = (base >> 2) | ((size >> 3) - 1)     // size >= 8
```

Örnek: 32 KiB RAM, taban 0:

```
pmpaddr0 = 0x0000_0FFF
pmpcfg0  = NAPOT | R | W | X     // 0x1F, kilit yoksa
```

### 7.3 Eşleme kuralları

1. En düşük numaralı eşleşen giriş karar verir.
2. Hiçbir giriş eşleşmezse yalnızca **M** erişebilir; U fault alır.
3. Eşleşen giriş kilitli değilse M kısıtlanmaz.
4. `L=1` ise kural M’de de geçerlidir. `L` reset’e kadar yapışkandır.
5. Giriş *N* kilitliyse `pmpcfg` baytı ve `pmpaddrN` yazılamaz (yazma yok sayılır).
6. Giriş *N+1* kilitli TOR ise `pmpaddrN` de kilitlenir.

PMP hem fetch hem load/store için uygulanır. Reddedilen erişim veri yoluna çıkmaz; UART FIFO’su gibi yan etkili okumalar fault durumunda gerçekleşmez.

PMP CSR yazısından hemen sonraki komutlar yeni izinlerle yeniden değerlendirilir. Görev geçişinde PMP’yi güncelledikten sonra ek bir `FENCE` gerekmez; yine de `FENCE` zararsızdır.

### 7.4 RTOS için pratik PMP kullanımı

4 giriş dardır. Tipik bölüşüm:

| Giriş | Örnek kullanım |
|---|---|
| 0 | RTOS / paylaşılan kod (U’ya X veya hiç erişim yok) |
| 1 | Çalışan görevin kodu (R+X) |
| 2 | Çalışan görevin verisi / yığını (R+W) |
| 3 | İzin verilen MMIO penceresi veya ikinci veri bölgesi |

Tüm RAM’i U’ya açmak yalıtımı kaldırır. MMIO’yu U’ya açmak sürücüleri U’ya taşır; aksi halde sürücüler M’de kalır ve U `ECALL` ile ister.

Kilit (`L`) kullanılıyorsa o giriş reset’e kadar değişmez. Görev geçişinde PMP güncellenecekse girişleri kilitlemeyin.

U’ya ilk kez inmeden önce en az bir giriş açılmalıdır. Aksi halde ilk U fetch’i instruction access fault üretir.

---

## 8. Bellek haritası

Haritada olmayan her veri adresi load/store access fault üretir. Fetch yalnızca RAM’den yapılabilir; MMIO’dan veya boş adresten fetch instruction access fault’tur.

| Adres | Boyut | Birim |
|---|---|---|
| `0x0000_0000`–`0x0000_7FFF` | 32 KiB | RAM (kod + veri + yığın) |
| `0x1000_0000` | 16 B | IRQ denetleyicisi |
| `0x1000_0010` | 16 B | Makine zamanlayıcısı |
| `0x1000_1000` | 32 B | UART0 — pinler duruyor; IMU artık I2C kullanır |
| `0x1000_2000` | 32 B | UART1 — telemetri |
| `0x1000_3000` | 32 B | UART2 — DE2 RS-232 konsol |
| `0x1000_4000` | 8 B | GPIO |
| `0x1000_5000` | 32 B | Quadrature decoder |
| `0x1000_6000` | 32 B | I2C master — BNO055 |

DE2 üzerindeki harici SRAM (512 KiB) ve SDRAM bu sürümde haritada yoktur. 32 KiB, RTOS + görevler + yığınlar için toplam bütçedir.

RAM’de çalışan kodu yazıp aynı yerden fetch etmek (self-modifying code) desteklenmez. `FENCE.I` yoktur.

Önerilen linker yerleşimi: `ORIGIN = 0x00000000`, `LENGTH = 32K`. Yığınlar RAM’in üstünden aşağı büyür. Trap vektörü RAM içinde, 4 bayta hizalı bir adreste olmalıdır.

MMIO bölgeleri 4 KiB sayfa olarak ayrılmıştır; her sayfada yalnızca yukarıdaki yazmaç aralığı geçerlidir. Sayfanın geri kalanı fault’tur. PMP ile MMIO’yu U’dan gizlemek için ilgili sayfayı U girişlerinin dışında bırakın.

---

## 9. IRQ denetleyicisi (`0x1000_0000`)

Standart PLIC veya CLINT yoktur. Bu blok UART, encoder ve I2C kesmelerini `mip.MEIP` altında toplar ve `mip.MSIP` üretir.

| Ofset | Adres | Erişim | Anlam |
|---|---|---|---|
| `+0x0` | `0x1000_0000` | RO | Ham kaynak seviyeleri |
| `+0x4` | `0x1000_0004` | RW | Kaynak enable |
| `+0x8` | `0x1000_0008` | RW | bit 0 = MSIP |

Kaynak bitleri:

| Bit | Kaynak |
|---|---|
| 0 | UART0 (`int`) |
| 1 | UART1 (`int`) |
| 2 | UART2 (`int`) |
| 3 | Encoder 0 |
| 4 | Encoder 1 |
| 5 | I2C master (`wb_inta_o`) |

`pending` yazmacı kaynak hatlarının o andaki seviyesini gösterir; yazılım bu yazmaca yazarak temizleyemez. UART temizliği UART tarafında, encoder temizliği quadrature `irq_status` yazmacında, I2C temizliği komut yazmacındaki IACK ile yapılır.

`MEIP = |(pending & enable)`. Enable reset’te 0’dır.

GPIO, timer ve yazılım kesmesi bu `pending` yazmacında görünmez. Timer doğrudan `mip.MTIP`’e, MSIP doğrudan `mip.MSIP`’e gider.

32-bit hizalı `lw`/`sw` kullanın. Diğer bitler 0 okunur.

---

## 10. Zamanlayıcı (`0x1000_0010`)

CLINT yerleşimi (`mtime` @ `0xBFF8`) kullanılmaz. Yazmaçlar:

| Ofset | Adres | Erişim | Anlam |
|---|---|---|---|
| `+0x0` | `0x1000_0010` | RW | `mtime[31:0]` |
| `+0x4` | `0x1000_0014` | RW | `mtime[63:32]` |
| `+0x8` | `0x1000_0018` | RW | `mtimecmp[31:0]` |
| `+0xC` | `0x1000_001C` | RW | `mtimecmp[63:32]` |

- `mtime` her çekirdek saatinde 1 artar (24 074 074 Hz).
- `time`/`timeh` CSR’leri aynı `mtime` değerini verir.
- `timer_irq` (`mip.MTIP`) koşulu: `mtime >= mtimecmp`.
- Reset’te `mtimecmp` tümü 1’dir; ilk karşılaştırma yazılım kurana kadar kesme gelmez.

`mtimecmp` güncellerken **önce yüksek yarıyı, sonra düşük yarıyı** yazın. Tersi sırada ara değerde sahte bir eşleşme oluşabilir.

Periyodik tick örneği (T çevrim):

```
mtimecmp = mtime + T
```

İşleyicide bir sonraki son tarihi `mtimecmp += T` ile ilerletin; `mtime + T` kullanmak işleyici gecikmesini tick’e ekler.

Yaklaşık dönüşümler:

| Süre | Çevrim |
|---|---|
| 1 µs | ≈ 24 |
| 1 ms | 24 074 |
| 10 ms | 240 741 |
| 1 s | 24 074 074 |

`mtime` yazılabilir. RTOS zaman tabanını bozmamak için `mtime`’a yazmayın; yalnızca okuyun ve `mtimecmp` programlayın.

---

## 11. UART (16550)

Üç bağımsız 16550 vardır. Hepsi aynı yazmaç düzenini kullanır. OpenCores `uart16550` (16550 uyumlu, 16 bayt RX/TX FIFO) kullanılır.

Tabanlar:

| UART | Taban | Kart bağlantısı |
|---|---|---|
| UART0 | `0x1000_1000` | kullanılmıyor; pinler GPIO_0[1:0] üzerinde duruyor |
| UART1 | `0x1000_2000` | Telemetri |
| UART2 | `0x1000_3000` | DE2 RS-232 |

Yazmaç *n* adresi: `taban + 4*n`. Veri bit `[7:0]` içindedir; üst bitler 0 okunur. `lw`/`sw` veya `lbu`/`sb` kullanın.

| n | Ofset | DLAB=0 | DLAB=1 |
|---|---|---|---|
| 0 | `+0x00` | RBR (okuma) / THR (yazma) | DLL |
| 1 | `+0x04` | IER | DLM |
| 2 | `+0x08` | IIR (okuma) / FCR (yazma) | |
| 3 | `+0x0C` | LCR | |
| 4 | `+0x10` | MCR | |
| 5 | `+0x14` | LSR | |
| 6 | `+0x18` | MSR | |
| 7 | `+0x1C` | SCR | |

Baud:

```
baud = f_clk / (16 * divisor)
divisor = 13  →  115741 baud  (+0.47 %, 115200 için yeterli)
```

8N1 kurulum sırası (standart 16550):

1. `LCR = 0x80` (DLAB=1)
2. `DLL = 13`, `DLM = 0`
3. `LCR = 0x03` (8 bit, parity yok, 1 stop, DLAB=0)
4. `FCR = 0x07` (FIFO aç, RX/TX FIFO sıfırla) — isteğe bağlı tetik seviyesi
5. `IER` ile istenen kesmeler

Bu gerçeklemede UART kesmesi **MCR.OUT2’ye bağlı değildir**. Yine de taşınabilir sürücü OUT2’yi 1 yapabilir.

Modem pinleri karta bağlı değildir. CTS/DSR/RI/DCD girişleri 0’dır. Akış denetimi yoktur.

Kesme hattı seviye olarak IRQ denetleyicisine gider. İşleyici IIR’yi okuyup nedeni ayırmalı, RBR’yi boşaltmalı veya LSR’yi okuyarak hattı düşürmelidir. IIR bit 0 = 0 ise kesme bekliyordur (standart 16550).

UART0 hâlâ haritada ve pinlerde durur. BNO055 bu sürümde I2C ile konuşur (aşağıda). Sensör reset’i GPIO bit 31 ile yapılır.

---

## 12. GPIO (`0x1000_4000`)

| Ofset | Adres | Erişim | Anlam |
|---|---|---|---|
| `+0x0` | `0x1000_4000` | RW | Çıkış yazmacı |
| `+0x4` | `0x1000_4004` | RO | Giriş pinleri (senkronize) |

GPIO kesmesi yoktur. Giriş değişimi için yoklama gerekir.

Kart eşlemesi:

| Bitler | Yön | Kart |
|---|---|---|
| `gpio_out[17:0]` | çıkış | `LEDR[17:0]` |
| `gpio_out[26:18]` | çıkış | `LEDG[8:0]` |
| `gpio_out[31]` | çıkış | BNO055 reset: **1 = reset’te tut**, 0 = çalıştır (`IMU_RESET_N = !gpio_out[31]`) |
| `gpio_in[17:0]` | giriş | `SW[17:0]` |
| `gpio_in[20:18]` | giriş | `KEY[3:1]`, **basılı = 1** |
| diğer giriş bitleri | | 0 |

`KEY[0]` GPIO’da yoktur; sistem reset’idir.

Reset sonrası `gpio_out = 0` olduğu için BNO055 reset’ten çıkmış olur. Sensörü kontrollü başlatmak için önce bit 31’i 1 yapın, bekleyin, sonra 0 yapın.

Bayt/yarım yazmalar çıkış yazmacının yalnızca ilgili baytlarını günceller. 32-bit `sw` tüm yazmacı değiştirir; LED güncellerken IMU reset bitini koruyun.

---

## 13. Quadrature decoder (`0x1000_5000`)

İki kanal vardır. Donanım A/B işaretlerini x4 sayar. Her kanalın geçerli adımı veya çözülemeyen geçişi seviye kesmesi üretir. Sayım CPU’dan bağımsızdır; işleyici geç kalsa da sayaç güncel kalır.

| Ofset | Adres | Erişim | Anlam |
|---|---|---|---|
| `+0x0` | `0x1000_5000` | RW | Kanal 0 sayacı, işaretli 32-bit |
| `+0x4` | `0x1000_5004` | RW | Kanal 1 sayacı, işaretli 32-bit |
| `+0x8` | `0x1000_5008` | R; herhangi bir yazma sıfırlar | Kanal 0 hata sayısı |
| `+0xC` | `0x1000_500C` | R; herhangi bir yazma sıfırlar | Kanal 1 hata sayısı |
| `+0x10` | `0x1000_5010` | R; write-1-to-clear | Kesme durumu |
| `+0x14`–`+0x1C` | | R: 0 | Kullanılmıyor |

`irq_status` (`+0x10`) bitleri:

| Bit | Anlam |
|---|---|
| 0 | Kanal 0 geçerli adım bekliyor |
| 1 | Kanal 1 geçerli adım bekliyor |
| 2 | Kanal 0 hata bekliyor |
| 3 | Kanal 1 hata bekliyor |

Kanal 0 kesmesi bit 0 veya 2 set iken, kanal 1 kesmesi bit 1 veya 3 set iken yüksektir. Bu hatlar IRQ denetleyicisinde sırasıyla bit 3 ve 4’tür.

Davranış:

- A, B’den önde giderse sayaç artar.
- A ve B aynı anda değişirse adım çözülmez; ilgili hata sayacı artar.
- Girişler 8 saat çevrimi kararlı olduktan sonra kabul edilir; kısa glitch yok sayılır ve kesme üretmez.
- Reset sonrası ilk kararlı seviye başlangıç konumudur; bu geçiş sayılmaz ve kesme üretmez.
- Sayaç yazılarak ofsetlenebilir. Yazma ile bir artış aynı çevrime denk gelirse yazma kazanır.
- Pending, yazılım W1C yapana kadar kalır. Aynı kanalda yeni adımlar sayacı artırır; pending zaten 1 olduğu için ikinci bir kenar oluşmaz.
- W1C ile aynı çevrimde gelen yeni olay biti 1 bırakır.

Kesme işleyici sırası:

1. `count0` / `count1` (ve gerekirse hata sayaçları) oku
2. `irq_status` oku
3. Görülen bitleri `irq_status`’a yazarak temizle
4. Sayaçları yeniden oku; değiştiyse 1’e dön

Sayaç okunmadan pending temizlenirse, temizlik ile okuma arasında gelen adım bir sonraki olaya kadar yazılımda görünmez. Odometri yine `count_now - count_prev` kullanır; kesme yalnızca “yeni örnek var” bildirimidir.

Hızlı motorda her x4 adım ayrı kesme üretir. İşleyici kısa tutulmalı, asıl odometri hesabı görevde yapılmalıdır.

---

## 14. I2C master (`0x1000_6000`)

OpenCores I2C master. BNO055 bu bloğa bağlıdır. Yazmaçlar 4 bayt aralıklıdır; veri `[7:0]` içindedir. `lw`/`sw` veya `lbu`/`sb` kullanın. Her erişim 2 wait cycle alır.

| Ofset | Adres | Yazma | Okuma |
|---|---|---|---|
| `+0x00` | `0x1000_6000` | PRERlo | PRERlo |
| `+0x04` | `0x1000_6004` | PRERhi | PRERhi |
| `+0x08` | `0x1000_6008` | CTR | CTR |
| `+0x0C` | `0x1000_600C` | TXR | RXR |
| `+0x10` | `0x1000_6010` | CR | SR |

CTR: bit 7 = EN (çekirdeği aç), bit 6 = IEN (kesme). Komut vermeden önce EN=1 olmalıdır.

CR bitleri: 7 STA, 6 STO, 5 RD, 4 WR, 3 ACK (1 = NACK gönder), 0 IACK.

SR bitleri: 7 RxACK (0 = slave ACK verdi), 6 BUSY, 5 AL, 1 TIP, 0 IF.

100 kHz için `PRER = 47` (`PRERlo=47`, `PRERhi=0`) 24.074 MHz’de. Formül: `PRER = clk/(5*SCL) - 1`.

TIP yalnızca RD/WR sırasında 1’dir. Yalnız STO komutu TIP kurmaz; tamamlanmayı SR.IF ile bekleyin. IF, CR’ye IACK yazılarak temizlenir. IEN=1 ise aynı olay IRQ denetleyicisinde bit 5’i kaldırır.

BNO055 saat uzatması (clock stretching) kullanır; master SCL’nin slave tarafından düşük tutulmasını bekler. 7-bit adres: çoğu GY-BNO055’te ADR düşük/boş ise `0x28`, ADR yüksek ise `0x29`. Yazılım her iki adresi de deneyebilir. CHIP_ID yazmacı `0x00`, beklenen değer `0xA0`. Bu aşamada sürücü yoktur; sözleşme donanımı tarif eder.

I2C hatları açık drain’dir. FPGA yalnızca düşük sürer; boşta pull-up gerekir.

---

## 15. Kart pinleri (yazılımın bilmesi gerekenler)

GPIO 3.3 V LVTTL’dir.

| İşlev | Sinyal | Not |
|---|---|---|
| Saat | `CLOCK_50` | 50 MHz; çekirdek 24.074 MHz |
| Reset | `KEY[0]` | |
| UART2 | DE2 `UART_RXD` / `UART_TXD` | RS-232 |
| UART0 TX/RX | GPIO_0 `[0]` / `[1]` | pinler duruyor; IMU I2C kullanır |
| BNO055 reset_n | GPIO_0 `[2]` | `!gpio_out[31]` |
| UART1 TX/RX | GPIO_0 `[3]` / `[4]` | Telemetri |
| ENC0 A/B | GPIO_0 `[5]` / `[6]` | |
| ENC1 A/B | GPIO_0 `[7]` / `[8]` | |
| BNO055 SDA | GPIO_0 `[9]` | açık drain, JP1 pin 10 |
| BNO055 SCL | GPIO_0 `[10]` | açık drain, JP1 pin 13 |

GY-BNO055 I2C için PS jumper pad’leri kapalı kalmalıdır. VIN 3.3 V. SDA/SCL’de kart pull-up’ı yoksa 3.3 V’a 4.7 kΩ. Pololu benzeri 5 V encoder çıkışları 3.3 V’a indirilmelidir.

---

## 16. Bellek ve MMIO erişim kuralları

- MMIO’yu `volatile` kabul edin.
- 32-bit çevre birimlerine hizalı `lw`/`sw` kullanın.
- UART ve I2C’ye `lbu`/`sb` veya `lw`/`sw` kullanın; veri `[7:0]`’dadır.
- Haritasız adrese erişim trap’tir; “0 okunur” varsaymayın.
- Cihaz yazmaçlarını U görevine açmak PMP kararıdır; varsayılan güvenli yol sürücüleri M’de tutmaktır.

---

## 17. RTOS için önerilen yazılım iskeleti

Bu bir zorunlu tasarım değildir; donanımın izin verdiği asgari iskelettir.

**Bağlam (görev başına):** `x1`–`x31`, `mepc` olarak saklanan PC, ayrıcalık (`MPP`), gerekirse PMP görüntüsü. `mstatus` içindeki `MPP` dönüşte kullanılır. FPU yoktur; kayan yazmaç yoktur.

**Sistem çağrısı:** U `ECALL` → cause 8 → M işleyici → `mepc+4` → `MRET`.

**Tick:** `mtimecmp` ile periyodik MTI. İşleyici zamanlayıcıyı çalıştırır.

**Sürücü kesmeleri:** MEI altında UART0/1/2, encoder 0/1 ve I2C. İşleyici IRQ `pending` okur; UART için IIR, encoder için `irq_status`, I2C için SR.IF / IACK işler.

**GPIO / düğme:** tick içinde veya ayrı bir M görevinde yoklama. Encoder için yoklama gerekmez.

**Boşta:** `WFI` yok; düşük öncelikli idle döngüsü.

**Ölçüm:** `rdcycle` / `rdinstret` / `rdtime`. U’dan okunacaksa `mcounteren = 7`.

**Yalıtım testi:** U görevi kendi PMP bölgesi dışına fetch/load/store dener; cause 1 / 5 / 7 beklenir. İzinli erişimler başarılı olmalıdır.

---

## 18. Sık sorulan sorular

**Hangi `-march` kullanılmalı?**  
`rv32im_zicsr_zicntr`. `c`, `a`, `f`, `d` eklemeyin.

**Açılış adresi nedir?**  
`0x0000_0000`. İmaj RAM’in başına yerleşmelidir.

**Trap vektörü nereye konmalı?**  
RAM içinde herhangi bir 4 bayta hizalı adres. Reset `mtvec=0` olduğu için açılış kodu ilk iş olarak `mtvec` yazmalıdır.

**Vektörlü kesme var mı?**  
Hayır. Tüm trap’ler `mtvec`’e gider.

**PLIC / CLINT var mı?**  
Hayır. IRQ denetleyicisi `0x1000_0000`, timer `0x1000_0010`.

**Kesmeler iç içe alınır mı?**  
Donanım hayır. İşleyici `MIE` açarsa yazılım iç içe kesmeye izin verebilir; `mepc`/`mcause` tek kattır, yazılımın saklaması gerekir.

**U modunda `MIE=0` iken kesme gelir mi?**  
Evet. Makine kesmeleri U’da her zaman açıktır.

**`WFI` ile beklenebilir mi?**  
Hayır. Illegal instruction olur.

**Atomik komut var mı?**  
Hayır. Tek hart’ta kesme kapatmak yeterlidir.

**Kullanıcı görevi `cycle` okuyabilir mi?**  
`mcounteren.CY=1` ise evet. Reset’te kapalıdır.

**`time` ile `mtime` aynı mı?**  
Evet. `time` CSR’si `mtime`’ı gösterir.

**PMP olmadan U’ya inilir mi?**  
İnilir, fakat ilk U bellek erişimi fault üretir. Reset PMP’si U’ya hiçbir yer açmaz.

**Kaç PMP bölgesi var?**  
4. TOR ile bitişik aralıklar kurulabilir; yine de giriş sayısı 4’tür.

**PMP kilitlenince ne olur?**  
O giriş reset’e kadar değişmez ve M modunu da bağlar.

**32 KiB yetmezse SRAM kullanılır mı?**  
Bu sürümde hayır. Harici SRAM/SDRAM haritada yoktur.

**Kod RAM’e yazılıp çalıştırılabilir mi?**  
Hayır. Self-modifying code ve `FENCE.I` yoktur. İmaj sentezde yüklenir.

**Encoder kesmesi var mı?**  
Evet. Quadrature bloğu her geçerli adımda veya hatada pending kurar; IRQ denetleyicisinde bit 3 (kanal 0) ve bit 4 (kanal 1) enable edilir. Temizlik `0x1000_5010` üzerine W1C yazmaktır.

**GPIO kesmesi var mı?**  
Hayır. `gpio_in` yoklanır.

**Hangi UART IMU, hangisi telemetri?**  
IMU artık I2C (`0x1000_6000`) kullanır. UART0 pinleri durur ama IMU’ya bağlı değildir. UART1 = telemetri, UART2 = RS-232 konsol.

**I2C/BNO055 kartta nasıl yoklanır?**  
`programs/i2c_demo.hex` bağımsız bir bring-up imajıdır. LEDR[7:0] CHIP_ID, [8] 0x28 ACK, [9] 0x29 ACK, [10] ID=0xA0, [11] hiç ACK yok, [12] timeout; LEDG[0] test bitti. UART2 aynı sonucu 115200 8N1 basar. Kart şu an `kernel.hex` yükler; bu testi çalıştırmak için `INIT_FILE` geçici olarak `programs/i2c_demo.hex` yapılmalı veya Quartus ile bellek imajı güncellenmelidir. SW[0] kapalıyken 700 ms POR beklenir.

**115200 için divisor nedir?**  
13.

**Timer 1 ms kaç çevrimdir?**  
24074.

**`mtime` CLINT adresinde mi?**  
Hayır. `0x1000_0010`.

**Misaligned load yazılımla mı tamamlanır?**  
Hayır. Donanım trap üretir; işleyici isterse emüle edebilir. RTOS’un buna ihtiyacı yoktur; derleyici hizalı erişim üretir.

**`FENCE` gerekli mi?**  
Bu platformda görünür bir etkisi yoktur; yine de yasal no-op’tur.

**Tek hart `mhartid`?**  
0.

**Kart üzerinde çalışıyor mu?**  
Sentez ve simülasyon geçmiştir. Fiziksel kart testi henüz yapılmamıştır.

**C toolchain hazır mı?**  
Bu depoda hazır bir C akışı yoktur. RTOS projesi kendi derleme, linker betiği ve hex üretimini kurmalıdır. İmaj 8192 kelimelik `$readmemh` biçiminde olmalıdır.

---

## 19. Bu sürümde bilinçli olarak yok sayılanlar

Yazılım bunlara güvenmemelidir:

- `WFI`
- Zifencei / `FENCE.I` / self-modifying code
- A, C, F, D uzantıları
- S modu, MMU, PLIC, CLINT
- GPIO kesmeleri
- Harici SRAM / SDRAM
- Çok hart
- Donanım debug modülü
- Çalışma anında UART üzerinden program yükleme

Donanım değişirse bu belge RTL ile birlikte güncellenmelidir.
