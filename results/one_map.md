| Offset | Register | Access | Reset | Meaning |
|---|---|---|---|---|
| 0x00 | `ID` | ro | 0x4f4e0100 | the letters ON and the version 1.0 |
| 0x04 | `STATUS` | ro | 0 | bit 0 TX_BUSY: the way from the memory to the stream works; bit 1 RX_BUSY: the way from the stream to the memory works; bit 2 TX_ERROR: the memory has answered with an error; bit 3 RX_ERROR: the same on the other way; bit 4 TOO_LONG: the last packet was longer than its room |
| 0x08 | `EVENTS` | w1c | 0 | each bit stays 1 until a 1 is written; bit 0 TX: the packet has left; bit 1 RX: a packet has arrived |
| 0x0C | `IRQ_ENABLE` | rw | 0 | which events interrupt the processor |
| 0x10 | `TX_ADDRESS` | rw | 0 | where the packet is, whole words |
| 0x14 | `TX_SIZE` | rw | 0 | its bytes; the write starts the job |
| 0x18 | `RX_ADDRESS` | rw | 0 | where the next packet goes |
| 0x1C | `RX_ROOM` | rw | 0 | bytes there; the write starts the job |
| 0x20 | `RX_BYTES` | ro | 0 | size of the packet that arrived |
