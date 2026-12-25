# The laboratory

A Zynq-7000 on a PC: the program runs in QEMU, in AMD's version of it, and the hardware in the PL is your real VHDL in a simulator. `bridge.py` connects both.

| File | What it does |
|---|---|
| `setup.sh` | gets the source code of the emulator from AMD's page on GitHub, changes two places and compiles it into `~/zynq-lab` |
| `arty-z7.dts` | the parts of the board that the emulator builds |
| `arty-z7-pl.dts` | the same with a door to the PL: GP0, GP1, HP0 and the interrupts |
| `bootrom.S` | what processor 1 does until it is called |
| `bridge.py` | the messages of the emulator become transfers on the pins of the design, and back |
| `run.py` | compiles a program, starts everything and shows the UART; its first lines describe the options |
| `live.py`, `live_net.py` | the recorder in the simulator, connected to the network of Linux (Chapters 23 to 25) |
| `drops.py` | how many packets wait in Linux while a program sleeps (Chapter 25) |

## What setup.sh changes in the emulator

1. **WFI.** In AMD's version, the instruction WFI is a pause without a length, because the emulator normally runs together with a second one. Here the processor sleeps until an interrupt comes, and the time jumps to it.
2. **A timer that starts itself again.** While the processor sleeps, such a timer moved the time to its *next* period before the interrupt of the first one was served. One period was lost.

## What is different from the chip

| | In the laboratory | On the Arty Z7-20 |
|---|---|---|
| One instruction | always 2 ns | depends on the data, the caches and the neighbors |
| Private and global timer | 100 MHz | 325 MHz |
| TTC | 133 MHz | 108.3 MHz |
| Caches | none; the instructions for them do nothing | 32 KB + 32 KB for each processor, and 512 KB |
| UART | a character needs no time | 86.8 µs with 115,200 baud |
| Timers during an access to the PL | they stand still until the answer is there, so a loop that polls a register of the PL looks up to five times too fast; let the program sleep with `wfi`, or count in the PL | they go on |
| Memory after the start | full of zeros | unknown |
| Error answer of the PL (SLVERR, DECERR) | ignored, a read gives 0 | data abort |
| `ps7_init`, PLL and DDR controller | the registers exist and do nothing | Chapters 5 and 6 |
| Loading the PL from a program (PCAP) | not possible | Chapter 21 |
| Watchdogs | they count, but the chip does not start again | Chapter 24 |
| Interrupt priorities, MMU, faults, both processors, exclusive accesses | like the chip | |

`sw/zynq.h` knows the two different clocks: `run.py` compiles with `-DLAB`, and `tools/board.sh` compiles the same program for the board without it.

With one processor, a run gives the same result every time, to the last nanosecond. The option `--smp 2` switches the second processor on, and both take turns. With `--free` they really run at the same time on two processors of the PC. Then a race can show itself, and the times have no meaning any more.

## Two sides, one time

The emulator and the simulator stop after each *quantum*, 1 µs if you do not change it, and wait for the other side. A smaller quantum makes an interrupt of the PL more exact in time and the run slower. An access to a register of the PL is always exact, because the processor waits for the answer.
