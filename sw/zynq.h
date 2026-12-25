// zynq.h - the registers of the Zynq-7000 that the book uses
// behind each address: the name in the register chapter of UG585
#pragma once
#include <stdint.h>

// [reg
#define REG(address) (*(volatile uint32_t *)(address))
// ]reg

// [uart
#define UART_CR           REG(0xE0000000)             // XUARTPS_CR_OFFSET
#define UART_MR           REG(0xE0000004)             // XUARTPS_MR_OFFSET
#define UART_IER          REG(0xE0000008)  // XUARTPS_IER_OFFSET
#define UART_IDR          REG(0xE000000C)  // XUARTPS_IDR_OFFSET
#define UART_ISR          REG(0xE0000014)  // XUARTPS_ISR_OFFSET
#define UART_BAUDGEN      REG(0xE0000018)  // XUARTPS_BAUDGEN_OFFSET
#define UART_RXTOUT       REG(0xE000001C)  // XUARTPS_RXTOUT_OFFSET
#define UART_RXWM         REG(0xE0000020)  // XUARTPS_RXWM_OFFSET
#define UART_SR           REG(0xE000002C)             // XUARTPS_SR_OFFSET
#define UART_FIFO         REG(0xE0000030)  // XUARTPS_FIFO_OFFSET
#define UART_BAUDDIV      REG(0xE0000034)  // Baud_rate_divider_reg0
enum { UART_RX_EMPTY = 1 << 1, UART_TX_EMPTY = 1 << 3,
       UART_TX_FULL = 1 << 4 };
enum { UART_IRQ_LEVEL = 1 << 0, UART_IRQ_LOST = 1 << 5,
       UART_IRQ_PAUSE = 1 << 8 };
// ]uart

// [slcr
#define SLCR_LOCK         REG(0xF8000004)             // SLCR_LOCK
#define SLCR_UNLOCK       REG(0xF8000008)             // SLCR_UNLOCK
#define SLCR_LOCKSTA      REG(0xF800000C)             // SLCR_LOCKSTA
#define ARM_PLL_CTRL      REG(0xF8000100)             // ARM_PLL_CTRL
#define DDR_PLL_CTRL      REG(0xF8000104)             // DDR_PLL_CTRL
#define IO_PLL_CTRL       REG(0xF8000108)             // IO_PLL_CTRL
#define ARM_CLK_CTRL      REG(0xF8000120)             // ARM_CLK_CTRL
#define UART_CLK_CTRL     REG(0xF8000154)             // UART_CLK_CTRL
#define FPGA0_CLK_CTRL    REG(0xF8000170)             // FPGA0_CLK_CTRL
#define CLK_621_TRUE      REG(0xF80001C4)             // CLK_621_TRUE
#define PSS_RST_CTRL      REG(0xF8000200)             // PSS_RST_CTRL
#define FPGA_RST_CTRL     REG(0xF8000240)             // FPGA_RST_CTRL
#define REBOOT_STATUS     REG(0xF8000258)             // REBOOT_STATUS
#define BOOT_MODE         REG(0xF800025C)             // BOOT_MODE
#define PSS_IDCODE        REG(0xF8000530)             // PSS_IDCODE
#define MIO_PIN(n)        REG(0xF8000700 + 4 * (n))   // MIO_PIN_00
#define LVL_SHFTR_EN      REG(0xF8000900)             // LVL_SHFTR_EN
#define OCM_CFG           REG(0xF8000910)             // OCM_CFG
// ]slcr

// [gic
#define GICC_CTLR         REG(0xF8F00100)             // ICCICR
#define GICC_PMR          REG(0xF8F00104)             // ICCPMR
#define GICC_BPR          REG(0xF8F00108)             // ICCBPR
#define GICC_IAR          REG(0xF8F0010C)             // ICCIAR
#define GICC_EOIR         REG(0xF8F00110)             // ICCEOIR
#define GICC_RPR          REG(0xF8F00114)             // ICCRPR
#define GICD_CTLR         REG(0xF8F01000)             // ICDDCR
#define GICD_ISENABLER(n) REG(0xF8F01100 + 4 * (n))   // ICDISER0
#define GICD_ICENABLER(n) REG(0xF8F01180 + 4 * (n))   // ICDICER0
#define GICD_ISPENDR(n)   REG(0xF8F01200 + 4 * (n))   // ICDISPR0
#define GICD_ICPENDR(n)   REG(0xF8F01280 + 4 * (n))   // ICDICPR0
#define GICD_ISACTIVER(n) REG(0xF8F01300 + 4 * (n))  // ICDABR0
#define GICD_IPRIORITYR(n) REG(0xF8F01400 + 4 * (n))   // ICDIPR0
#define GICD_ITARGETSR(n) REG(0xF8F01800 + 4 * (n))   // ICDIPTR0
#define GICD_PRIORITY(id) (((volatile uint8_t *)0xF8F01400)[id])
#define GICD_TARGET(id)   (((volatile uint8_t *)0xF8F01800)[id])
#define GICD_ICFGR(n)     REG(0xF8F01C00 + 4 * (n))   // ICDICFR0
#define GICD_SGIR         REG(0xF8F01F00)             // ICDSGIR
// ]gic

// [timers
#define GTIMER_LOW     REG(0xF8F00200)  // Global_Timer_Counter_Register0
#define GTIMER_HIGH       REG(0xF8F00204)
#define GTIMER_CTRL    REG(0xF8F00208)  // Global_Timer_Control_Register
#define PTIMER_LOAD       REG(0xF8F00600)  // Private_Timer_Load_Register
#define PTIMER_COUNT   REG(0xF8F00604)  // Private_Timer_Counter_Register
#define PTIMER_CTRL    REG(0xF8F00608)  // Private_Timer_Control_Register
// Private_Timer_Interrupt_Status_Register
#define PTIMER_ISR        REG(0xF8F0060C)
#define WATCHDOG_LOAD     REG(0xF8F00620)  // Watchdog_Load_Register
#define WATCHDOG_COUNT    REG(0xF8F00624)  // Watchdog_Counter_Register
#define WATCHDOG_CTRL     REG(0xF8F00628)  // Watchdog_Control_Register
#define WATCHDOG_RESET REG(0xF8F00630)  // Watchdog_Reset_Status_Register
#define WATCHDOG_OFF      REG(0xF8F00634)  // Watchdog_Disable_Register

#define TTC0_CLK          REG(0xF8001000)  // XTTCPS_CLK_CNTRL_OFFSET
#define TTC0_CTRL         REG(0xF800100C)  // XTTCPS_CNT_CNTRL_OFFSET
#define TTC0_COUNT        REG(0xF8001018)  // XTTCPS_COUNT_VALUE_OFFSET
#define TTC0_INTERVAL     REG(0xF8001024)  // XTTCPS_INTERVAL_VAL_OFFSET
#define TTC0_ISR          REG(0xF8001054)             // XTTCPS_ISR_OFFSET
#define TTC0_IER          REG(0xF8001060)             // XTTCPS_IER_OFFSET
// ]timers

// [swdt
#define SWDT_MODE         REG(0xF8005000)             // XWDTPS_ZMR_OFFSET
#define SWDT_CONTROL      REG(0xF8005004)             // XWDTPS_CCR_OFFSET
#define SWDT_RESTART   REG(0xF8005008)  // XWDTPS_RESTART_OFFSET
#define SWDT_STATUS       REG(0xF800500C)             // XWDTPS_SR_OFFSET
// ]swdt
#define RS_AWDT_CTRL      REG(0xF800024C)             // RS_AWDT_CTRL
#define MULTIBOOT_ADDR REG(0xF800702C)  // XDCFG_MULTIBOOT_ADDR_OFFSET

// [cache
#define SCU_CTRL          REG(0xF8F00000)  // SCU_CONTROL_REGISTER
// SCU_Invalidate_All_Registers_in_Secure_State
#define SCU_INVALIDATE    REG(0xF8F0000C)
#define L2_RAM            REG(0xF8000A1C)             // Reserved
#define L2_ID             REG(0xF8F02000)             // reg0_cache_id
#define L2_CTRL           REG(0xF8F02100)             // reg1_control
#define L2_AUX            REG(0xF8F02104)             // reg1_aux_control
#define L2_TAG_LATENCY    REG(0xF8F02108)  // reg1_tag_ram_control
#define L2_DATA_LATENCY   REG(0xF8F0210C)  // reg1_data_ram_control
#define L2_SYNC           REG(0xF8F02730)             // reg7_cache_sync
#define L2_INV_PA         REG(0xF8F02770)             // reg7_inv_pa
#define L2_INV_WAY        REG(0xF8F0277C)             // reg7_inv_way
#define L2_CLEAN_PA       REG(0xF8F027B0)             // reg7_clean_pa
#define L2_CLEAN_INV_PA   REG(0xF8F027F0)             // reg7_clean_inv_pa
// ]cache

// [ids
enum { IRQ_GLOBAL_TIMER = 27, IRQ_PRIVATE_TIMER = 29, IRQ_SWDT = 41,
       IRQ_TTC0 = 42,
       IRQ_UART0 = 59, IRQ_PL0 = 61, IRQ_PL8 = 84, IRQS = 96 };
// ]ids

// [clocks
#ifdef LAB                                // the emulator has its own idea
enum { HZ_TIMER = 100000000, HZ_CPU_1X = 133000000 };
#else
enum { HZ_TIMER = 325000000, HZ_CPU_1X = 108333333 };
#endif
enum { HZ_CPU = 650000000, HZ_UART = 100000000, HZ_PL = 100000000 };
// ]clocks
