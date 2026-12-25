"""catalog.py - every test of the book: its sources in rtl/, its top level, generics and the Python module."""

DMA = ["axi_pkg.vhd", "dma_map.vhd", "axil_file.vhd", "axi_join.vhd", "ring.vhd", "ring_ahead.vhd", "axi_monitor.vhd", "axi_read.vhd", "axi_write.vhd", "dma.vhd"]

MAC = ["crc_pkg.vhd", "reset_sync.vhd", "fifo_async.vhd", "axis_fifo.vhd", "mii_tx.vhd", "mii_rx.vhd", "eth_mac.vhd"]

NET = ["axis_fifo.vhd", "net_pkg.vhd", "net_rx.vhd", "net_tx.vhd", "net_udp.vhd"]

RECORDER = ["sync_bit.vhd", "spi_adc.vhd", "i2c_byte.vhd", "tmp102.vhd", "packer.vhd", "axis_fifo.vhd", "recorder.vhd"]

ONE = ["axi_pkg.vhd", "one_map.vhd", "axil_file.vhd", "axi_read.vhd", "axi_write.vhd", "dma_one.vhd", "axis_fifo.vhd", "one_loop.vhd"]
Z7 = [*DMA, *RECORDER, "axis_mux.vhd", "recorder_z7.vhd"]


def stream(name, **more):
    return {"src": [f"{name}.vhd"], "test": "test_stream", "top": name, **more}


TESTS = {
    "axis_fifo": stream("axis_fifo", gen={"AW": 4}),
    "axis_fifo-packets": stream("axis_fifo", gen={"AW": 6, "PACKETS": "true"}, env={"PACKETS": "1"}),
    "axis_up": stream("axis_up"),
    "axis_down": stream("axis_down"),
    "axis_mux": stream("axis_mux", gen={"N": 3}),
    "axis_copy": stream("axis_copy"),
    "axis_shift": stream("axis_shift"),
    **{f"sum_first{n}": {"src": ["axis_copy.vhd", "axis_fifo.vhd", "../tests/sum_first.vhd"], "test": "test_apart", "top": "sum_first", "gen": {"AW": n}} for n in (4, 5)},
    **{f"show-{n}": {"src": [f"axis_{n}.vhd"], "test": "test_apart", "top": f"axis_{n}", "gen": g} for n, g in (("down", {}), ("mux", {"N": 2}), ("copy", {}))},
    "axis_copy_n": {"src": ["axis_copy_n.vhd"], "test": "test_apart", "top": "axis_copy_n"},
    "axis_mux_fast": stream("axis_mux_fast", gen={"N": 3}),
    "axis_mux_fast-clocks": {"src": ["axis_mux_fast.vhd"], "test": "test_apart", "top": "axis_mux_fast"},
    "axis_check": stream("axis_check"),
    "packet_count": stream("packet_count"),
    "packet_check": stream("packet_check", gen={"WORDS": 8}),
    "axil_wall": {"src": ["axil_wall.vhd"], "test": "test_axi", "top": "axil_wall", "gen": {"LIMIT": 100}},
    "axi_ram": {"src": ["axi_ram.vhd"], "test": "test_axi", "top": "axi_ram", "gen": {"AW": 12}},
    "show-burst": {"src": ["axi_ram.vhd"], "test": "test_burst", "top": "axi_ram", "gen": {"AW": 12}},
    "burst_check": {"src": ["burst_check.vhd"], "test": "test_burst", "top": "burst_check"},
    "axi_ram_err": {"src": ["axi_ram_err.vhd"], "test": "test_burst", "top": "axi_ram_err"},
    "axi_ram_reg": {"src": ["skid.vhd", "axi_ram.vhd", "axi_ram_reg.vhd"], "test": "test_axi", "top": "axi_ram_reg", "gen": {"AW": 12}, "env": {"TOP": "axi_ram"}},
    **{f"axi_{x}{'' if w == 32 else w}": {"src": [f"axi_{x}.vhd"], "test": "test_move", "top": f"axi_{x}", "gen": {"DW": w}} for x in ("write", "read") for w in (32, 64)},
    "axi_xbar": {"src": ["axi_pkg.vhd", "axi_xbar_rd.vhd", "axi_xbar_wr.vhd", "axi_xbar.vhd"], "test": "test_axi", "top": "axi_xbar"},
    **{f"speed-{b}": {"src": ["axi_read.vhd", "axi_monitor.vhd", "read_bench.vhd"], "test": "test_speed", "top": "read_bench", "gen": {"BOXES": b}, "env": {"BOXES": str(b)}} for b in (1, 2, 4, 8)},
    "speed-4x4": {"src": ["axi_read.vhd", "axi_monitor.vhd", "read_bench.vhd"], "test": "test_speed", "top": "read_bench", "gen": {"BOXES": 4, "LONG": 4}, "env": {"BOXES": "4", "BEATS": "4"}},
    **{f"spi_adc-{k}": {"src": ["spi_adc.vhd"], "test": "test_links", "top": "spi_adc", "gen": {"LATE": k}, "env": {"LATE": str(k)}} for k in (0, 1, 2)},
    "spi_adc-wave": {"src": ["spi_adc.vhd"], "test": "test_links", "top": "spi_adc", "gen": {"N": 1, "LATE": 1}, "env": {"WAVE": "12"}},
    "adc_sum": {"src": ["adc_sum.vhd"], "test": "test_links", "top": "adc_sum"},
    "tmp102": {"src": ["sync_bit.vhd", "i2c_byte.vhd", "tmp102.vhd"], "test": "test_links", "top": "tmp102", "gen": {"PATIENCE": 100000}},
    "tmp102-resets": {"src": ["sync_bit.vhd", "i2c_byte.vhd", "tmp102.vhd"], "test": "test_links", "top": "tmp102", "gen": {"PATIENCE": 100000}, "env": {"RESETS": "1"}},
    "i2c_scan": {"src": ["sync_bit.vhd", "i2c_byte.vhd", "i2c_scan.vhd"], "test": "test_links", "top": "i2c_scan"},
    **{f"cobs_{x}": {"src": ["crc_pkg.vhd", f"cobs_{x}.vhd"], "test": "test_links", "top": f"cobs_{x}"} for x in ("enc", "dec")},
    **{f"ddr_pair{k}": {"src": ["reset_sync.vhd", "fifo_async.vhd", "ddr_tx.vhd", "ddr_rx.vhd", "../tests/ddr_pair.vhd"], "test": "test_links", "top": "ddr_pair", "gen": {"SKEW": k}, "env": {"SKEW": str(k)}, "unisim": True} for k in (-5100, -4900, 0, 4900, 5100)},
    "ddr_pair-wave": {"src": ["reset_sync.vhd", "fifo_async.vhd", "ddr_tx.vhd", "ddr_rx.vhd", "../tests/ddr_pair.vhd"], "test": "test_links", "top": "ddr_pair", "env": {"WAVE": "1"}, "unisim": True},
    "word_find": {"src": ["word_find.vhd"], "test": "test_links", "top": "word_find"},
    "word_watch": {"src": ["word_watch.vhd"], "test": "test_links", "top": "word_watch", "gen": {"FRAME": 32}},
    "slip_enc": {"src": ["slip_enc.vhd"], "test": "test_links", "top": "slip_enc"},
    "eth_mac": {"src": MAC, "test": "test_eth", "top": "eth_mac"},
    "net_udp": {"src": [*NET, "../tests/net_flat.vhd"], "test": "test_eth", "top": "net_flat"},
    "packet_demo": {"src": ["packer.vhd", "axis_fifo.vhd", "../tests/packet_demo.vhd"], "test": "test_recorder", "top": "packet_demo"},
    "recorder": {"src": RECORDER, "test": "test_recorder", "top": "recorder", "gen": {"TEMP_EVERY": 20000, "AW": 10}},
    "mdio_read": {"src": ["mdio_read.vhd"], "test": "test_eth", "top": "mdio_read"},
    "mdio_write": {"src": ["mdio_write.vhd", "../tests/mdio_flat.vhd"], "test": "test_eth", "top": "mdio_flat"},
    "udp_sum": {"src": ["net_pkg.vhd", "udp_sum.vhd"], "test": "test_eth", "top": "udp_sum"},
    "still_there": {"src": ["still_there.vhd"], "test": "test_recorder", "top": "still_there", "gen": {"LIMIT": 100}},
    "whole_a7": {"src": [*dict.fromkeys([*RECORDER, "axis_down.vhd", *NET, *MAC]), "recorder_net.vhd", "mdio_read.vhd", "recorder_a7.vhd", "../tests/whole_a7.vhd"], "test": "test_whole", "top": "whole_a7"},
    "dma": {"src": DMA, "test": "test_dma", "top": "dma"},
    "dma-ahead": {"src": DMA, "test": "test_dma", "top": "dma", "gen": {"AHEAD": "true"}},
    "dma_one": {"src": ONE[:-2], "test": "test_one", "top": "dma_one"},
    "where": {"src": DMA, "test": "test_where", "top": "dma"},
    "axis_watch": {"src": ["axis_watch.vhd"], "test": "test_where", "top": "axis_watch"},
    "where-ahead": {"src": DMA, "test": "test_where", "top": "dma", "gen": {"AHEAD": "true"}, "env": {"AHEAD": "1"}},
    "ring": {"src": DMA, "test": "test_ring", "top": "dma"},
    "ring-ahead": {"src": DMA, "test": "test_ring", "top": "dma", "gen": {"AHEAD": "true"}, "env": {"AHEAD": "1"}},
    "job_queue": {"src": ["job_queue.vhd"], "test": "test_one", "top": "job_queue"},
    "any_byte": {"src": ["axis_shift.vhd", "axi_write.vhd", "../tests/any_byte.vhd"], "test": "test_write", "top": "any_byte"},
    "write-cuts": {"src": ["axi_write.vhd"], "test": "test_write", "top": "axi_write"},
    **{f"burst_cut{n}": {"src": ["burst_cut.vhd"], "test": "test_write", "top": "burst_cut", "gen": {"LOW": n}} for n in (2, 3)},
    "order-old": {"src": ["axi_ram.vhd"], "test": "test_order", "top": "axi_ram", "gen": {"AW": 12}},
    "order_gate": {"src": ["order_gate.vhd"], "test": "test_order", "top": "order_gate"},
    "axi_nobody": {"src": ["axi_pkg.vhd", "axi_nobody.vhd", "../tests/nobody_flat.vhd"], "test": "test_order", "top": "nobody_flat"},
    "axi_xbar-reads": {"src": ["axi_pkg.vhd", "axi_xbar_rd.vhd", "axi_xbar_wr.vhd", "axi_xbar.vhd"], "test": "test_order", "top": "axi_xbar"},
    "first_fault": {"src": ["first_fault.vhd"], "test": "test_order", "top": "first_fault"},
    **{f"wall-late{n}": {"src": ["axil_wall.vhd"], "test": "test_order", "top": "axil_wall", "gen": {"LIMIT": n}} for n in (8, 100)},
}

# Chapter 26: each block with its mistake and without it
for k in (1, 2, 3, 4, 5, 6, 7, 9, 10, 11, 12):
    for v in ("bad", "good"):
        TESTS[f"bug{k:02}-{v}"] = {"src": [*(["crc_pkg.vhd"] if k == 10 else []), f"bugs/bug{k:02}.vhd"], "test": "test_bugs", "top": f"bug{k:02}", "version": v}

TESTS["bug06-late"] = {**TESTS["bug06-bad"], "env": {"LATE": "60"}}      # Exercise 26.4


def rules(which, **gen):
    return {"src": [f"rtl/axis_{x}.vhd" for x in ("fifo", "up", "down", "mux", "copy")] + ["formal/axis_rules.vhd"], "top": "axis_rules", "gen": {"WHICH": which, **gen}}


PROOFS = {
    "fifo": rules(0),
    "fifo-packets": rules(0, PACKETS=1),
    "up": rules(1),
    "down": rules(2),
    "mux": rules(3),
    "copy": rules(4),
    # one block and one rule (Chapter 5)
    **{n: {"src": ["rtl/axis_fifo.vhd", "rtl/axis_up.vhd", "rtl/axis_mux.vhd", "formal/more_rules.vhd"], "top": "more_rules", "gen": {"WHICH": k}} for k, n in enumerate(("fifo-shows", "up-keep", "mux-fair"))},
}

# programs for the laboratory: tools/run.py
LIB = ["uart.c", "print.c", "gic.c", "irq.S", "timer.c", "mmu.c", "fault.c", "fault.S", "cache.c"]
PROGRAMS = {
    "one": {"src": ["one.c"], "pl": ONE, "top": "one_loop", "quantum": 100, "log": True,
            "expect": [r"1000 bytes came back, 0 words are wrong, status 0", r"one packet needs \d+ ns, the program works in \d+ of them"]},
    **{f"loop{n}": {"src": ["loop.c", "ring.c"], "pl": Z7, "top": "recorder_z7", "generics": g, "latency": t,
                    "expect": [r"every \d packets: \d+ interrupts, 0 wrong, \d+ us, \d+ % of them asleep"] * 3 + [r"words \d+ %, no data \d+ %, no room \d+ %, nothing \d+ %", r"latency \d+ clocks"]}
       for n, g, t in (("", {}, 0), ("-30", {}, 30), ("-ahead", {"AHEAD": "true"}, 30))},
    "show": {"src": ["show.c", "ring.c"], "pl": Z7, "top": "recorder_z7",
             "expect": [r"\.{8}  empty", r"D{5}\.{3}  five.*", r"rrDDD\.{3}  two.*", r"\.rDDD\.{3}  the.*", r"\.rDDDD\.\.  and.*"]},
    "forward": {"src": ["forward.c", "ring.c"], "pl": Z7, "top": "recorder_z7", "expect": [r"100 packets forwarded, 0 words wrong"]},
    "record": {"src": ["record.c", "ring.c"], "pl": Z7, "top": "recorder_z7", "generics": {"TEMP_EVERY": 20000}, "parts": "bench",
               "expect": ["12 packets, 0 missing, 0 failed", r"channel 0: \d+ to \d+, mean \d+", r"temperature 21\.5 degrees"]},
    # the netlist is made by tools/vendor.tcl; it belongs to AMD and stays on this PC
    "amd": {"src": ["amd.c"], "pl": ["axi_pkg.vhd", "axi_join.vhd", "axis_fifo.vhd", "amd_loop.vhd"], "top": "amd_loop", "fast": True, "netlists": ["build/tmp/vendor/amd_dma.v"],
            "expect": [r"every \d packets: 200 arrived, 0 wrong, \d+ interrupts"] * 2 + [r"status: [0-9a-f]+ [0-9a-f]+"]},
    "amd_long": {"src": ["amd_long.c"], "pl": ["axi_pkg.vhd", "axi_join.vhd", "axis_fifo.vhd", "amd_loop.vhd"], "top": "amd_loop", "fast": True, "netlists": ["build/tmp/vendor/amd_dma.v"],
                 "expect": [r"60 packets in \d+ buffers, 0 bytes wrong"]},
    "amd_parts": {"src": ["amd_parts.c"], "pl": ["axi_pkg.vhd", "axi_join.vhd", "axis_fifo.vhd", "amd_loop.vhd"], "top": "amd_loop", "fast": True, "netlists": ["build/tmp/vendor/amd_dma.v"],
                  "expect": ["buffer 0: status 88000200, first word a0", "buffer 1: status 80000200, first word 7c", "buffer 2: status 84000010, first word fc", "buffer 3: status 00000000, first word 0"]},
}
for v in ("bad", "good"):                                  # Chapter 26, Bug 8
    PROGRAMS[f"bug08{'' if v == 'bad' else '-good'}"] = {
        "src": ["bugs/bug08.c", "ring.c"], "pl": Z7, "top": "recorder_z7", "mutate_sw": {"bugs/bug08.c": lambda t, v=v: __import__("bugs").version(t, v).replace("../ring.h", "ring.h")},
        "expect": [r"round \d+ stands still", r"the DMA has stored \d+ packets, the program has seen \d+"] if v == "bad" else ["250 rounds, 500 packets"]}
