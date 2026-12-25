# NAND install: writing OpenWrt from the SD card

The package `nand-install` adds `/sbin/nand_install`. It writes the running
system, the bootloader, the FPGA bitstream and the kernel from the SD card into
the board NAND.

The script builds on the author's idea
([`Antminer_S9_OpenWRT`](https://github.com/alexsys87/Antminer_S9_OpenWRT)):
the write order is kept, safety checks are added.

## What it does

| Mode | What it does |
|---|---|
| `--full` (default) | writes the root filesystem into UBI, then `boot`, `uboot`, `uboot_env`, `fpga`, `kernel` |
| `--system` | writes the root filesystem only; the bootloader is not touched |
| `--dry-run` | writes nothing: runs the checks, prints the plan and creates a stamp valid for 10 minutes |

The root filesystem is copied from `/rom` — the immutable part of the running
system, not from the overlay layer. Temporary files and the SD card itself are
therefore never copied. Clear the SD card overlay before the install:
`firstboot -y && reboot` (see Usage). Old settings in the overlay stay on the
card and may distort the later board check.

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
   file. Its exit code is always 0 (`mtd.c` ignores the result), so the script
   reads the `Success` line itself. The second U-Boot copy is written with
   `mtd -p <offset> write` and checked with `nanddump` and `cmp`.
8. **Log.** Every step goes to `/tmp/nand_install.log` and to the console.

## Requirements

- NAND partitions in the device tree: `boot`, `uboot`, `fpga`, `uboot_env`,
  `kernel`, `rootfs` (see the board DTS).
- Packages `mtd`, `ubi-utils`, `nand-utils` (installed as dependencies).

## Usage

From the console (booted from the SD card):

```sh
firstboot -y && reboot           # clear the SD card overlay and reboot
nand_install --dry-run           # check the plan, nothing is written
nand_install --full --yes        # write everything without the INSTALL prompt
nand_install --full              # the same, but asks for INSTALL
```

`--full` is the default: the root filesystem into UBI and the five partitions
(`boot`, `uboot`, `uboot_env`, `fpga`, `kernel`). `--system` writes only UBI and
leaves the bootloader untouched. Without `--yes` the script asks for the word
`INSTALL`.

From LuCI: *System → Commands* has two entries, `NAND: dry-run (nothing
written)` and `NAND: install (after dry-run)`. The second runs
`nand_install --full --yes`. Run the dry-run first; the install entry works
only within 10 minutes after it.

## Limits

These limits do not affect the normal installation; they explain why two
loaders are needed and how to recover. Action is required only if boot fails.
- **NAND bootloader environment.** The loader keeps its environment in the
  `uboot_env` partition as two 128-Kb copies with a copy number. The file
  `bootloader/author/uboot_env_nand.bin` is built from `bootloader/author/env_vars.txt`, and
  `/etc/fw_env.config` lists both copies. The FAT partition keeps
  `uboot_env.bin` for the SD loader and `uboot_env_nand.bin` for NAND; the
  installer writes the second. After `nand_install --full`, set the boot jumpers
  to NAND (`0 1 0 0`), remove the card and power on. If it fails, boot from the
  card again.
- **Bootloader files.** The default mainline pair uses one SPL and one U-Boot
  image: `uboot.bin` is a copy of `u-boot.img`. The author pair differs:
  `u-boot.img` boots from the SD card, `uboot.bin` boots from NAND and carries
  the NAND boot commands. The installer writes `uboot.bin`.
- **NAND uses on-die ECC.** The hardware description sets
  `nand-ecc-mode = "on-die"`, `nand-on-flash-bbt` and the author's timings. If
  the kernel writes with hardware ECC, the board does not start: the red LED
  lights and there is no console output. The installer refuses `--full` unless
  `boot.bin` contains the NAND driver (`OnDie ECC` in the author SPL or
  `Micron on-die ECC` in the mainline SPL); `--force` bypasses the check for
  recovery.
- The script does not create the partition table and does not change the
  hardware description.
- It does not verify the filesystem after writing; that is done by the build
  checks and by booting the board.
- A failed bootloader write cannot be repaired from NAND; boot from the SD card
  again and repeat the install.
