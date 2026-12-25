cd "$(dirname "$0")/.."
TAG=a7 bash tools/viv.sh tools/build.tcl recorder_a7 xc7a35ticsg324-1L recorder_a7.xdc crc_pkg.vhd reset_sync.vhd sync_bit.vhd fifo_async.vhd axis_fifo.vhd mii_tx.vhd mii_rx.vhd eth_mac.vhd net_pkg.vhd net_rx.vhd net_tx.vhd net_udp.vhd spi_adc.vhd i2c_byte.vhd tmp102.vhd packer.vhd recorder.vhd axis_down.vhd recorder_net.vhd mdio_read.vhd recorder_a7.vhd
