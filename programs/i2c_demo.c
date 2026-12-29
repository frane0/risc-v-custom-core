// Board bring-up: reset the BNO055, probe I2C addresses 0x28 and 0x29,
// read CHIP_ID, and show the result on the DE2 LEDs and UART2.
//
// LEDR[7:0]  CHIP_ID (expect 0xA0)
// LEDR[8]    0x28 ACKed
// LEDR[9]    0x29 ACKed
// LEDR[10]   CHIP_ID == 0xA0
// LEDR[11]   neither address ACKed
// LEDR[12]   I2C command timed out
// LEDG[0]    test finished

#include <stdint.h>

#define GPIO_OUT     (*(volatile uint32_t *)0x10004000u)
#define GPIO_IN      (*(volatile uint32_t *)0x10004004u)
#define UART2_BASE   0x10003000u
#define I2C_BASE     0x10006000u

#define I2C_PRERLO   (*(volatile uint32_t *)(I2C_BASE + 0x00u))
#define I2C_PRERHI   (*(volatile uint32_t *)(I2C_BASE + 0x04u))
#define I2C_CTR      (*(volatile uint32_t *)(I2C_BASE + 0x08u))
#define I2C_TXR      (*(volatile uint32_t *)(I2C_BASE + 0x0Cu))
#define I2C_RXR      (*(volatile uint32_t *)(I2C_BASE + 0x0Cu))
#define I2C_CR       (*(volatile uint32_t *)(I2C_BASE + 0x10u))
#define I2C_SR       (*(volatile uint32_t *)(I2C_BASE + 0x10u))

#define UART_RBR_THR (*(volatile uint32_t *)(UART2_BASE + 0x00u))
#define UART_DLL     (*(volatile uint32_t *)(UART2_BASE + 0x00u))
#define UART_IER     (*(volatile uint32_t *)(UART2_BASE + 0x04u))
#define UART_DLM     (*(volatile uint32_t *)(UART2_BASE + 0x04u))
#define UART_FCR     (*(volatile uint32_t *)(UART2_BASE + 0x08u))
#define UART_LCR     (*(volatile uint32_t *)(UART2_BASE + 0x0Cu))
#define UART_LSR     (*(volatile uint32_t *)(UART2_BASE + 0x14u))

#define CR_STA       0x80u
#define CR_STO       0x40u
#define CR_RD        0x20u
#define CR_WR        0x10u
#define CR_ACK       0x08u
#define CR_IACK      0x01u

#define SR_RXACK     0x80u
#define SR_IF        0x01u

#define IMU_RESET    (1u << 31)
#define CORE_HZ      24074074u
#define I2C_TIMEOUT  2000000u

static void delay_cycles(uint32_t cycles)
{
    uint32_t start;
    __asm__ volatile ("csrr %0, mcycle" : "=r"(start));
    while (1) {
        uint32_t now;
        __asm__ volatile ("csrr %0, mcycle" : "=r"(now));
        if ((now - start) >= cycles)
            break;
    }
}

static void uart2_init(void)
{
    UART_IER = 0;
    UART_LCR = 0x80;
    UART_DLL = 13;
    UART_DLM = 0;
    UART_LCR = 0x03;
    UART_FCR = 0x07;
}

static void uart2_putc(char c)
{
    while ((UART_LSR & 0x20u) == 0)
        ;
    UART_RBR_THR = (uint32_t)(uint8_t)c;
}

static void uart2_puts(const char *s)
{
    while (*s)
        uart2_putc(*s++);
}

static void uart2_hex8(uint8_t value)
{
    static const char hex[] = "0123456789ABCDEF";
    uart2_putc(hex[value >> 4]);
    uart2_putc(hex[value & 0x0Fu]);
}

static int i2c_wait(uint8_t *status)
{
    uint32_t waited = 0;
    uint8_t sr;

    do {
        sr = (uint8_t)I2C_SR;
        waited++;
        if (waited >= I2C_TIMEOUT)
            return -1;
    } while ((sr & SR_IF) == 0);

    *status = sr;
    return 0;
}

static int i2c_command(uint8_t command, uint8_t *status)
{
    I2C_CR = CR_IACK;
    I2C_CR = command;
    return i2c_wait(status);
}

static int i2c_probe(uint8_t addr7)
{
    uint8_t status;
    int acked;

    I2C_TXR = (uint32_t)((addr7 << 1) | 0u);
    if (i2c_command(CR_STA | CR_WR, &status) != 0)
        return -1;
    acked = (status & SR_RXACK) ? 0 : 1;
    if (i2c_command(CR_STO, &status) != 0)
        return -1;
    return acked;
}

static int i2c_read_reg(uint8_t addr7, uint8_t reg, uint8_t *value)
{
    uint8_t status;

    I2C_TXR = (uint32_t)((addr7 << 1) | 0u);
    if (i2c_command(CR_STA | CR_WR, &status) != 0)
        return -1;
    if (status & SR_RXACK)
        return -2;

    I2C_TXR = reg;
    if (i2c_command(CR_WR, &status) != 0)
        return -1;
    if (status & SR_RXACK)
        return -2;

    I2C_TXR = (uint32_t)((addr7 << 1) | 1u);
    if (i2c_command(CR_STA | CR_WR, &status) != 0)
        return -1;
    if (status & SR_RXACK)
        return -2;

    if (i2c_command(CR_RD | CR_ACK | CR_STO, &status) != 0)
        return -1;

    *value = (uint8_t)I2C_RXR;
    return 0;
}

int main(void)
{
    uint32_t leds = 0;
    uint8_t chip_id = 0;
    int ack28;
    int ack29;
    int timeout = 0;
    int read_ok = 0;
    uint8_t addr = 0;

    uart2_init();
    uart2_puts("I2C demo\r\n");

    GPIO_OUT = IMU_RESET;
    delay_cycles(CORE_HZ / 100u);
    GPIO_OUT = 0;
    // SW[0] skips the 700 ms POR wait so the same image can be simulated quickly.
    if ((GPIO_IN & 1u) == 0)
        delay_cycles((CORE_HZ / 1000u) * 700u);

    I2C_PRERLO = 47;
    I2C_PRERHI = 0;
    I2C_CTR = 0x80;

    ack28 = i2c_probe(0x28);
    ack29 = i2c_probe(0x29);
    if (ack28 < 0 || ack29 < 0)
        timeout = 1;

    if (ack28 > 0)
        addr = 0x28;
    else if (ack29 > 0)
        addr = 0x29;

    if (addr != 0) {
        int rc = i2c_read_reg(addr, 0x00, &chip_id);
        if (rc == 0)
            read_ok = 1;
        else if (rc == -1)
            timeout = 1;
    }

    leds = chip_id;
    if (ack28 > 0)
        leds |= (1u << 8);
    if (ack29 > 0)
        leds |= (1u << 9);
    if (read_ok && (chip_id == 0xA0u))
        leds |= (1u << 10);
    if ((ack28 <= 0) && (ack29 <= 0))
        leds |= (1u << 11);
    if (timeout)
        leds |= (1u << 12);

    GPIO_OUT = leds | (1u << 18);

    uart2_puts("ACK28=");
    uart2_putc(ack28 > 0 ? '1' : '0');
    uart2_puts(" ACK29=");
    uart2_putc(ack29 > 0 ? '1' : '0');
    uart2_puts(" ID=");
    uart2_hex8(chip_id);
    uart2_puts(timeout ? " TIMEOUT\r\n" : "\r\n");

    for (;;)
        ;
}
