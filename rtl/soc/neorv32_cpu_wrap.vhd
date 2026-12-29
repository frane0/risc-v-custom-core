-- GHDL conversion wrapper. Generics are fixed to the comparison setup:
-- RV32IM + Zicsr + Zicntr, boot from 0x0, XBUS only, no internal memories.
library ieee;
use ieee.std_logic_1164.all;

library neorv32;

entity neorv32_cpu_wrap is
  port (
    clk_i      : in  std_ulogic;
    rstn_i     : in  std_ulogic;
    irq_msi_i  : in  std_ulogic;
    irq_mti_i  : in  std_ulogic;
    irq_mei_i  : in  std_ulogic;
    mtime_i    : in  std_ulogic_vector(63 downto 0);
    xbus_adr_o : out std_ulogic_vector(31 downto 0);
    xbus_dat_o : out std_ulogic_vector(31 downto 0);
    xbus_we_o  : out std_ulogic;
    xbus_sel_o : out std_ulogic_vector(3 downto 0);
    xbus_stb_o : out std_ulogic;
    xbus_cyc_o : out std_ulogic;
    xbus_dat_i : in  std_ulogic_vector(31 downto 0);
    xbus_ack_i : in  std_ulogic;
    xbus_err_i : in  std_ulogic
  );
end entity;

architecture neorv32_cpu_wrap_rtl of neorv32_cpu_wrap is
begin
  core: entity neorv32.neorv32_top
    generic map (
      CLOCK_FREQUENCY  => 24074074,
      BOOT_MODE_SELECT => 1,
      BOOT_ADDR_CUSTOM => x"00000000",
      RISCV_ISA_C      => false,
      RISCV_ISA_M      => true,
      RISCV_ISA_U      => false,
      RISCV_ISA_Zicntr => true,
      PMP_NUM_REGIONS  => 0,
      IMEM_EN          => false,
      DMEM_EN          => false,
      XBUS_EN          => true,
      XBUS_TIMEOUT     => 2048,
      IO_GPIO_NUM      => 0,
      IO_CLINT_EN      => false,
      IO_UART0_EN      => false,
      IO_UART1_EN      => false,
      IO_TWI_EN        => false
    )
    port map (
      clk_i      => clk_i,
      rstn_i     => rstn_i,
      xbus_adr_o => xbus_adr_o,
      xbus_dat_o => xbus_dat_o,
      xbus_we_o  => xbus_we_o,
      xbus_sel_o => xbus_sel_o,
      xbus_stb_o => xbus_stb_o,
      xbus_cyc_o => xbus_cyc_o,
      xbus_dat_i => xbus_dat_i,
      xbus_ack_i => xbus_ack_i,
      xbus_err_i => xbus_err_i,
      irq_msi_i   => irq_msi_i,
      irq_mti_i   => irq_mti_i,
      irq_mei_i   => irq_mei_i,
      mtime_ext_i => mtime_i
    );
end architecture;
