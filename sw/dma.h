// dma.h - made from dma.regs by regmap.py, do not edit
#pragma once
#include "zynq.h"

#ifndef DMA_BASE
#define DMA_BASE 0x43C00000
#endif

#define DMA_ID           REG(DMA_BASE + 0x00)
#define DMA_CONTROL      REG(DMA_BASE + 0x04)
#define DMA_STATUS       REG(DMA_BASE + 0x08)
#define DMA_EVENTS       REG(DMA_BASE + 0x0C)
#define DMA_IRQ_ENABLE   REG(DMA_BASE + 0x10)
#define DMA_IRQ_COUNT    REG(DMA_BASE + 0x14)
#define DMA_IRQ_TIME     REG(DMA_BASE + 0x18)
#define DMA_TX_RING      REG(DMA_BASE + 0x1C)
#define DMA_TX_COUNT     REG(DMA_BASE + 0x20)
#define DMA_TX_KICK      REG(DMA_BASE + 0x24)
#define DMA_TX_INDEX     REG(DMA_BASE + 0x28)
#define DMA_RX_RING      REG(DMA_BASE + 0x2C)
#define DMA_RX_COUNT     REG(DMA_BASE + 0x30)
#define DMA_RX_KICK      REG(DMA_BASE + 0x34)
#define DMA_RX_INDEX     REG(DMA_BASE + 0x38)
#define DMA_RX_PACKETS   REG(DMA_BASE + 0x3C)
#define DMA_MON_RUN      REG(DMA_BASE + 0x40)
#define DMA_MON_CLOCKS   REG(DMA_BASE + 0x44)
#define DMA_MON_BEATS    REG(DMA_BASE + 0x48)
#define DMA_MON_NO_DATA  REG(DMA_BASE + 0x4C)
#define DMA_MON_NO_ROOM  REG(DMA_BASE + 0x50)
#define DMA_MON_NOTHING  REG(DMA_BASE + 0x54)
#define DMA_MON_BURSTS   REG(DMA_BASE + 0x58)
#define DMA_MON_LATENCY  REG(DMA_BASE + 0x5C)

enum { CONTROL_TX_ON = 1 << 0, CONTROL_RX_ON = 1 << 1,
       CONTROL_RUN = 1 << 2 };
enum { STATUS_TX_WAITS = 1 << 0, STATUS_RX_WAITS = 1 << 1 };
enum { EVENTS_TX = 1 << 0, EVENTS_RX = 1 << 1, EVENTS_ERROR = 1 << 2 };
