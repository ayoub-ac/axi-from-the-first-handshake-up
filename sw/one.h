// one.h - made from one.regs by regmap.py, do not edit
#pragma once
#include "zynq.h"

#ifndef ONE_BASE
#define ONE_BASE 0x43C00000
#endif

#define ONE_ID           REG(ONE_BASE + 0x00)
#define ONE_STATUS       REG(ONE_BASE + 0x04)
#define ONE_EVENTS       REG(ONE_BASE + 0x08)
#define ONE_IRQ_ENABLE   REG(ONE_BASE + 0x0C)
#define ONE_TX_ADDRESS   REG(ONE_BASE + 0x10)
#define ONE_TX_SIZE      REG(ONE_BASE + 0x14)
#define ONE_RX_ADDRESS   REG(ONE_BASE + 0x18)
#define ONE_RX_ROOM      REG(ONE_BASE + 0x1C)
#define ONE_RX_BYTES     REG(ONE_BASE + 0x20)

enum { STATUS_TX_BUSY = 1 << 0, STATUS_RX_BUSY = 1 << 1,
       STATUS_TX_ERROR = 1 << 2, STATUS_RX_ERROR = 1 << 3,
       STATUS_TOO_LONG = 1 << 4 };
enum { EVENTS_TX = 1 << 0, EVENTS_RX = 1 << 1 };
