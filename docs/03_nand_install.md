# NAND install: writing OpenWrt from the SD card

The package `nand-install` adds `/sbin/nand_install`. It writes the running
system, the bootloader, the FPGA bitstream and the kernel from the SD card into
the board NAND.

The **idea is the author's**: a script from his second project
[`Antminer_S9_OpenWRT`](https://github.com/alexsys87/Antminer_S9_OpenWRT). This
package keeps his write order and adds safety checks.

## What it does

| Mode | Writes |
|---|---|
| `--full` (default) | root filesystem into UBI, then `boot`, `uboot`, `uboot_env`, `fpga`, `kernel` |
| `--system` | root filesystem only; the bootloader is not touched |

The root filesystem is copied from `/rom` — the read-only squashfs of the
running system — not from the live overlay. Temporary files and the SD card
itself are therefore never copied.

## Safety model

1. **Preconditions.** Root, booted from SD (not from NAND), all NAND partitions
   present in `/proc/mtd`.
2. **Input checks.** Required files exist; signatures and sizes match
   (FSBL header, uImage magic, gzip, FIT); every file fits its partition; the
   system fits the rootfs partition.
3. **Dry run.** `--dry-run` performs all checks, prints the plan and creates a
   stamp valid for 10 minutes. A write without a fresh stamp is refused.
4. **Confirmation.** Without `--yes` the script asks for the word `INSTALL`.
5. **Lock.** `flock` prevents two installs at once.
6. **Two stages.** The system is written first; the bootloader only after that.
7. **Read-back.** `mtd verify` compares each written partition with the source
   file.
8. **Log.** Every step goes to `/tmp/nand_install.log` and to the console.

## Usage

From the console (booted from the SD card):

```sh
nand_install --dry-run          # check the plan, nothing is written
nand_install                    # asks for the word INSTALL
```

From LuCI (if `luci-app-commands` is installed): *System → Commands* has two
entries, `NAND: dry-run` and `NAND: install`. Run the dry-run first; the
install entry works only within 10 minutes after it.

## Requirements

- NAND partitions in the device tree: `boot`, `uboot`, `fpga`, `uboot_env`,
  `kernel`, `rootfs` (see the board DTS).
- Packages `mtd`, `ubi-utils`, `nand-utils` (installed as dependencies).

## Limits

- **NAND boot needs the environment in the redundant format.** The NAND U-Boot
  (`uboot.bin`, 2016.03) keeps its environment in the `uboot_env` partition as
  two 128-Kb copies with a serial byte in `flags`. The earlier file was a single
  512-Kb copy made for the SD U-Boot, so the NAND bootloader reported
  `bad CRC, using default environment` and fell back to the Bitmain layout.
  The NAND image is generated from `bootloader/env_vars.txt`,
  and `/etc/fw_env.config` lists both copies. The FAT partition keeps two files:
  `uboot_env.bin` for the SD U-Boot and `uboot_env_nand.bin` for the NAND one;
  the installer writes the second into the `uboot_env` partition. Booting from
  NAND has been verified on the board: after `nand_install --full`, set the boot
  jumpers to NAND (`0 1 0 0`), remove the card and power on. If it fails, boot
  from the card again.
- **SD and NAND use different U-Boot images.** `u-boot.img` (2025.01) is loaded by
  the SPL from the FAT partition of the SD card. `uboot.bin` (2016.03) is loaded
  by the SPL from the NAND `uboot` partition and carries the NAND boot commands
  (`bootcmd=run $modeboot`). The installer writes `uboot.bin`; writing
  `u-boot.img` to NAND does not give a bootable system.
- **NAND must use on-die ECC.** The board DTS sets `nand-ecc-mode = "on-die"`,
  `nand-on-flash-bbt` and the author's timings. The BootROM and the SPL read the
  partitions with the chip's on-die ECC (Micron `2c:da`). If the kernel writes
  them with hardware ECC, the board does not start: the red LED lights and there
  is no console output. The installer refuses `--full` unless `boot.bin` contains
  the NAND driver (`OnDie ECC` marker); `--force` bypasses the check for recovery.
- The script does not create the partition table and does not change the device
  tree.
- It does not verify the filesystem after writing; that is done by the build
  checks and by booting the board.
- A failed bootloader write cannot be repaired from NAND; boot from the SD card
  again and repeat the install.
