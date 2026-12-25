| Offset | Register | Access | Reset | Meaning |
|---|---|---|---|---|
| 0x00 | `ID` | ro | 0x444d0100 | the letters DM and the version 1.0 |
| 0x04 | `CONTROL` | rw | 0 | bit 0 TX_ON: the ring from the memory to the stream works; bit 1 RX_ON: the ring from the stream to the memory works; bit 2 RUN: a wire for whoever makes the stream |
| 0x08 | `STATUS` | ro | 0 | bit 0 TX_WAITS: no descriptor belongs to the hardware; bit 1 RX_WAITS: no descriptor belongs to the hardware |
| 0x0C | `EVENTS` | w1c | 0 | each bit stays 1 until a 1 is written; bit 0 TX: packets have left; bit 1 RX: packets have arrived; bit 2 ERROR: the memory has answered with an error |
| 0x10 | `IRQ_ENABLE` | rw | 0 | which events interrupt the processor |
| 0x14 | `IRQ_COUNT` | rw | 0 | RX event after this number of packets |
| 0x18 | `IRQ_TIME` | rw | 0 | or this number of clocks after a packet |
| 0x1C | `TX_RING` | rw | 0 | address of the first descriptor |
| 0x20 | `TX_COUNT` | rw | 0 | number of descriptors |
| 0x24 | `TX_KICK` | wo | 0 | a write says: there is a new one |
| 0x28 | `TX_INDEX` | ro | 0 | descriptor in work |
| 0x2C | `RX_RING` | rw | 0 | address of the first descriptor |
| 0x30 | `RX_COUNT` | rw | 0 | number of descriptors |
| 0x34 | `RX_KICK` | wo | 0 | a write says: there is a new one |
| 0x38 | `RX_INDEX` | ro | 0 | descriptor in work |
| 0x3C | `RX_PACKETS` | ro | 0 | packets since the start |
| 0x40 | `MON_RUN` | rw | 0 | 1: the monitor counts, 0 to 1 clears it |
| 0x44 | `MON_CLOCKS` | ro | 0 | clocks since then |
| 0x48 | `MON_BEATS` | ro | 0 | a word moved on the read channel |
| 0x4C | `MON_NO_DATA` | ro | 0 | a burst was asked for, no word came |
| 0x50 | `MON_NO_ROOM` | ro | 0 | a word was there, nobody took it |
| 0x54 | `MON_NOTHING` | ro | 0 | nobody had asked for anything |
| 0x58 | `MON_BURSTS` | ro | 0 | bursts |
| 0x5C | `MON_LATENCY` | ro | 0 | sum of the clocks from address to word |
