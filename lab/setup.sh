#!/bin/bash
# setup.sh - builds the emulator of the book in ~/zynq-lab (Ubuntu, one time). Before it:
#   sudo apt install build-essential git ninja-build meson pkg-config flex bison python3-venv device-tree-compiler \
#                    libglib2.0-dev libpixman-1-dev libfdt-dev libslirp-dev libgcrypt20-dev
set -e
lab=${LAB:-$HOME/zynq-lab}; jobs=${JOBS:-4}
mkdir -p "$lab/bin" "$lab/build"; cd "$lab"
[ -d qemu ] || git clone -q --depth 1 -b xilinx_v2025.2 https://github.com/Xilinx/qemu.git
# AMD's version makes WFI a pause of zero length; ours sleeps until an interrupt comes, so that the time can jump to it
sed -i 's/if (cpu_has_work(cs) \&\& 0) {/if (cpu_has_work(cs)) {/; s/if (use_icount || 1) {/if (0) {/' qemu/target/arm/tcg/op_helper.c
# a timer that starts itself again must not move the time before its interrupt has woken the processor; the main loop moves it afterwards
sed -i '/^static void timerlist_rearm/,/^}/ s/icount_start_warp_timer();/;/' qemu/util/qemu-timer.c
export PATH=$lab/bin:/usr/bin:/bin
# newer systems describe libgcrypt only with pkg-config; the emulator asks libgcrypt-config
if ! command -v libgcrypt-config > /dev/null; then
  printf '#!/bin/sh\ncase "$1" in --version) o=--modversion;; *) o=$1;; esac\nexec pkg-config $o libgcrypt\n' > bin/libgcrypt-config
  chmod +x bin/libgcrypt-config
fi
cd build
[ -f build.ninja ] || nice ../qemu/configure --target-list=aarch64-softmmu --enable-fdt=system --enable-gcrypt --enable-plugins \
  --disable-docs --disable-werror --disable-sdl --disable-gtk --disable-vnc --disable-tools > configure.log 2>&1
nice ninja -j "$jobs" qemu-system-aarch64 > ninja.log 2>&1
mkdir -p ../plugins
for p in cache; do gcc -O2 -shared -fPIC $(pkg-config --cflags glib-2.0) -I../qemu/include/qemu ../qemu/contrib/plugins/$p.c -o ../plugins/lib$p.so; done
./qemu-system-aarch64 --version | head -1
