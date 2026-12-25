// uart.c - UART 0 of the processing system, by polling
#include "zynq_lib.h"

// [init
void uart_init(uint32_t baud) {
    uint32_t div = 7;                        // samples in one bit
    uint32_t cd = (HZ_UART + baud * div / 2) / (baud * div);
    UART_CR = 1 << 5 | 1 << 3;               // sender and receiver off
    UART_MR = 4 << 3;                        // 8 bits, no parity, 1 stop
    UART_BAUDGEN = cd;
    UART_BAUDDIV = div - 1;
    UART_RXWM = 1;
    UART_CR = 1 << 4 | 1 << 2 | 1 << 1 | 1 << 0;  // on, FIFOs empty
}
// ]init

// [put
void uart_put(char c) {
    if (c == '\n') uart_put('\r');
    while (UART_SR & UART_TX_FULL);
    UART_FIFO = c;
}

int uart_get(void) {
    return UART_SR & UART_RX_EMPTY ? -1 : (int)(UART_FIFO & 0xFF);
}

void uart_flush(void) {
    while (!(UART_SR & UART_TX_EMPTY));
}
// ]put

void finish(void) {
    uart_put(4);                             // end of transmission
    uart_flush();
    for (;;) wfi();
}
