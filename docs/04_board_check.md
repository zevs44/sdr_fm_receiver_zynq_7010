# Board check: the `run_diag_board.sh` diagnostics script

The script collects the state of the Antminer S9 board (Zynq-7010) into a single
log: the system, memory, the `/myscripts` directory, the hardware description
(device tree), radio, sound, NAND, network and services. Every check prints
`PASS`, `FAIL` or `SKIP`; the summary is the `TOTAL` and `RESULT` lines.

The same script runs on the board and inside QEMU during the build. A user runs
it with the default parameters; the pipeline runs it with `--profile qemu`,
which skips the checks that need the FPGA and NAND.

**Contents**

- [1. Requirements](#1-requirements)
- [2. Checks at a glance](#2-checks-at-a-glance)
- [3. Testing a new image on a card that was used before](#3-testing-a-new-image-on-a-card-that-was-used-before)
- [4. Running it](#4-running-it)
  - [4.1 Before boot: U-Boot](#41-before-boot-u-boot)
  - [4.2 Over UART](#42-over-uart)
  - [4.3 Over SSH](#43-over-ssh)
  - [4.4 Over LuCI](#44-over-luci)
  - [4.5 Parameters](#45-parameters)
- [5. Reading the output](#5-reading-the-output)
- [6. PS LED defaults](#6-ps-led-defaults)
- [7. Checking buttons S1 and S2](#7-checking-buttons-s1-and-s2)
- [8. Logging of custom commands](#8-logging-of-custom-commands)
- [9. NAND install and boot from NAND](#9-nand-install-and-boot-from-nand)
- [10. Checking the second bootloader copy](#10-checking-the-second-bootloader-copy)
- [11. Transferring the log](#11-transferring-the-log)
- [12. Limits](#12-limits)

## 1. Requirements

- The `/myscripts` directory and the `run_diag_board.sh` script are part of the
  image.
- For the LuCI launch — `luci-app-commands` (included in the image).
- Root rights: the script reads `/proc/mtd`, runs `fw_printenv` and
  `nand_install --dry-run`.

On the first boot the image sets mode `777` on the directory and the script
(`/etc/uci-defaults/91_board_scripts`). If the modes are missing, run
`chmod 777 /myscripts /myscripts/run_diag_board.sh`. Your own files in the
directory are left alone: the image adds `run_diag_board.sh`,
`run_b4_prereqs.sh` and `run_read_temperature.sh`.

## 2. Checks at a glance

| Group | Check | Expected result | In QEMU |
|---|---|---|---|
| System | `/etc/openwrt_release` with `DISTRIB_ID` | the OpenWrt version is printed | yes |
| System | the root filesystem is `squashfs` or `ubifs`; writes go to the `overlay` layer | read-only root, changes are kept in `overlay` | yes |
| System | `MemTotal` in `/proc/meminfo` is at least 400 000 kB (about 390 MB) | a 512 MB or 1 GB board | yes |
| `/myscripts` | directory exists, mode `777` | a user may write there | yes |
| `/myscripts` | `run_diag_board.sh` present, mode `777` | the script ships in the image | yes |
| Device tree | nodes `axi_i2s_adi@43c00000`, `fm-radio@43c60000`, `sound`, `audio_clock` | the PL nodes are present | yes |
| Device tree | six NAND partition labels | `boot`, `uboot`, `fpga`, `uboot_env`, `kernel`, `rootfs` | yes |
| Device tree | no `earlyprintk` in `/proc/cmdline` | the kernel debug parameter is gone | yes |
| LEDs | `/sys/class/leds` has `s9:red:usr`, `s9:green:usr`, `s9:red:inner`; all three are off by default | the LEDs are controlled; the inner one is active low | `SKIP` |
| Buzzer | `/sys/class/leds/s9:buzzer` exists | the piezo driver pin is declared and driven | `SKIP` |
| XADC | iio device named `xadc` | the internal ADC is enabled, die temperature is readable | `SKIP` |
| Buttons | the hardware description has `gpio-keys`; `gpio_button_hotplug` is loaded; `/etc/rc.button/vendor` is executable | `gpio-button-hotplug` delivers `reset` and `vendor` events and every press is logged to syslog and UART | `SKIP` |
| LuCI commands | the wrapper is executable, every `luci.@command` entry starts with it, a self-test call reaches syslog | custom commands from the web interface are logged | yes (syslog part `SKIP`) |
| Device tree | `mmc@e0100000` carries `cd-gpios` | card detection is configured | `SKIP` |
| SD card | `/dev/mmcblk0` exists when a card is inserted | card detection works | `SKIP` |
| LEDs PL | `M17/M19/L19/F16` are driven by the bitstream | observed visually: stereo lock, station, RDS sync, audio heartbeat; commands give no verdict | `SKIP` |
| Radio | `/dev/radio0` | the driver found the FPGA device | `SKIP` |
| Radio, LuCI | `/usr/bin/fm_radio` and `/dev/mem` | the FM radio buttons in LuCI can write the PL registers | `SKIP` |
| FM transmitter | `/usr/bin/fmtx`; `ubus call fmtx get_info` answers without an error | the FM transmitter buttons in LuCI work | `SKIP` |
| Sound | the `audio` card in `/proc/asound/cards` | the ALSA path and `simple-audio-card` are up | `SKIP` |
| Sound, `--sound` | playback of a tone on J2 (PDM) | the stream opens, audio reaches the delta-sigma DAC | `SKIP` |
| NAND | `/proc/mtd` with six labels | the NAND driver and layout are loaded | `SKIP` |
| NAND | free space: `df -Pk /`, `ubinfo -d 0` | at least 20 MiB free; volume size and LEB are printed | `SKIP` |
| NAND | `/etc/fw_env.config` and `fw_printenv` | the U-Boot environment is read from `uboot_env` | `SKIP` |
| NAND | `nand_install --dry-run` | sizes match, writing is possible | `SKIP` |
| Network | `eth0` with a DHCP address | the network works | `SKIP` |
| Network | hostname `owrt-zynq7010-XXXX` | the first-boot setup ran | yes |
| Network | `/etc/antminer-mac` | a persistent MAC was created | yes |
| Network | `network.lan.proto = dhcp` | the network configuration was applied | yes |
| Services | `/www/cgi-bin/luci` and `uhttpd` | the web interface is reachable | `SKIP` for the service |
| Services | `mympd` is running, port 8080 listens, `mpc status` answers | the myMPD web interface and MPD work | `SKIP` |
| b4 (optional) | binary, `/etc/b4/b4.json`, init script, `nft_queue` module | b4 is installed and running; `SKIP` when it is not installed | `SKIP` |

## 3. Testing a new image on a card that was used before

Writing a new image does not always remove the overlay — the layer of changes on
top of the image. On this board it lives in the free space of the SD card. If an
old `/myscripts/run_diag_board.sh` remains in the overlay, it hides the new copy,
and the log mixes two builds.

Clear the overlay before testing a new image and before a NAND install:

```sh
firstboot -y && reboot
```

The command removes the change layer and the settings; after `reboot` the board
boots from a clean `/rom`. Run it whenever the card was used before: after
changing the image, before the diagnostics and before `nand_install` (section 9).
Network settings, MAC and hostname are created anew on the first boot. A new card
does not need this step. Do not run it on a system whose settings you want to keep.

## 4. Running it

Check the bootloader first, then the system.

### 4.1 Before boot: U-Boot

The bootloader stage is not covered by the script. Interrupt autoboot with any key
and run:

```
bdinfo
printenv
mmc info
fatls mmc 0:1
nand info
mtd list
```

Expected: `DRAM: … 1 GiB` or `512 MiB`; in `fatls` — the expected files,
including `system.bit.gz`.

### 4.2 Over UART

```sh
/myscripts/run_diag_board.sh
```

The output goes to the console and to `/tmp/run_diag_board.log` at the same time.
A UART log (PuTTY, `All session output`) keeps the same text in full.

### 4.3 Over SSH

Replace `192.168.1.50` with the board address: the hostname is
`owrt-zynq7010-XXXX`, and the router shows the leased address.

```sh
ssh root@192.168.1.50 '/myscripts/run_diag_board.sh --log /tmp/run_diag_board.log'
scp root@192.168.1.50:/tmp/run_diag_board.log ./run_diag_board.log
```

### 4.4 Over LuCI

`System` → `Commands` → `DIAG: board check` (or `DIAG: board check with
sound`). The buttons are created by `/etc/uci-defaults/91_board_scripts` on the
first boot. The `TEMP: board temperature` button prints the XADC die temperature
from `/myscripts/run_read_temperature.sh`.

### 4.5 Parameters

| Parameter | Meaning |
|---|---|
| `--profile board` | the default profile: every check |
| `--profile qemu` | without FPGA and NAND: those groups report `SKIP` |
| `--log <file>` | duplicate the output into a file; default `/tmp/run_diag_board.log` |
| `--sound` | add a 1 kHz tone playback (about 5 seconds) |
| `--full` | add the full `dmesg` and `logread` |
| `-h`, `--help` | short help |

## 5. Reading the output

```
PASS  system: OpenWrt 25.12.6
FAIL  ALSA card: no "audio" card in /proc/asound/cards
SKIP  NAND partitions: NAND is not emulated in QEMU
TOTAL pass=17 fail=1 skip=4
RESULT: FAIL
```

- `FAIL` — the check did not pass: the image or the board differs from the
  expected state.
- `SKIP` — the check does not apply in this profile or under these conditions;
  it is not an error.
- Exit code: `0` — no `FAIL`, `1` — at least one `FAIL`, `2` — bad arguments.

The `TOTAL` and `RESULT` lines are the machine-readable summary; the pipeline
makes its decision on them.

## 6. PS LED defaults

All three PS LEDs are off after the first boot. `s9:red:inner` is wired
active-low, but the rule for the user is the same: `brightness=1` turns it on,
`0` turns it off. The defaults are written once by
`/etc/uci-defaults/98_antminer_leds`.

Read the state of all three LEDs in one loop:

```sh
for led in s9:red:usr s9:green:usr s9:red:inner; do
  echo "$led $(cat /sys/class/leds/$led/brightness)"
done
```

Control one LED at a time: `brightness=1` turns the LED on, `brightness=0` turns
it off.

```sh
echo 1 > /sys/class/leds/s9:red:usr/brightness      # red, user: on
echo 0 > /sys/class/leds/s9:red:usr/brightness      # off
echo 1 > /sys/class/leds/s9:green:usr/brightness    # green, user: on
echo 0 > /sys/class/leds/s9:green:usr/brightness    # off
echo 1 > /sys/class/leds/s9:red:inner/brightness    # red, inner: on
echo 0 > /sys/class/leds/s9:red:inner/brightness    # off
```

If a trigger drives an LED (for example `netdev` or `heartbeat`), manual
brightness is overwritten. Turn the trigger off first:
`echo none > /sys/class/leds/s9:red:usr/trigger`. The first-boot setup
`/etc/uci-defaults/98_antminer_leds` already sets `trigger=none` for all three.

## 7. Checking buttons S1 and S2

Both buttons are declared in the hardware description as `gpio-keys`.
`gpio-button-hotplug` delivers events, and `/etc/hotplug.d/button/00_log` writes
every press to syslog and to the serial console (`/dev/console`, UART `ttyPS0`).
This driver does not create a `/dev/input` device: the diagnostics check the
button description, the module and the handler.

The event name comes from the key code, not from the node label: the driver maps
`linux,code` to a fixed name (`0x198` → `reset`, `0x168` → `vendor`) and procd
runs `/etc/rc.button/<name>`. Button S2 is labelled `ip_get` in the device tree
and reports as `vendor`.

1. Open the log: `logread -f | grep -E 'button|ip-get'`, or watch the UART
   console: every event also appears there as `button: <name> <action> seen=<n>`.
2. Press S1 briefly (under 1 s): expect `button reset pressed seen=0` and
   `button reset released seen=0`; the board reboots.
3. Hold S1 for 5 s or more: the `seen` value reaches 5 or more; the board
   performs a factory reset and enters failsafe. This is destructive; use a
   test board only.
4. Press S2 briefly: expect `button vendor pressed/released`, then
   `ip-get: button released, renewing DHCP on lan` and `ip-get: address: <addr>`.
5. If no `button` lines appear, `run_diag_board.sh` reports
   `FAIL buttons: gpio-keys node is missing` or `FAIL buttons: ...00_log is
   missing`.

## 8. Logging of custom commands

The wrapper `/usr/libexec/antminer/run_logged` runs a command and writes two
syslog lines: `luci-command: start: <name>` before the command and
`luci-command: finish: <name> rc=<code> elapsed=<seconds>s` after it. The
wrapper's exit code is the command's exit code.

When LuCI starts a command, its output is not attached to a terminal. To show it
on the serial console, the wrapper repeats the two log lines and the command
output in `/dev/console`. syslog itself does not print them to the console. When
the wrapper is started from the console, the output already goes to the terminal,
so no repeat is needed.

The wrapper is part of the image, not a user script: use `/myscripts` for your
own scripts.

**From the console.** Run a command through the wrapper and read the log:

```sh
/usr/libexec/antminer/run_logged 'TEST: echo' /bin/echo ok
logread | grep 'luci-command'
```

Expected:

```text
... luci-command: start: TEST: echo
... luci-command: finish: TEST: echo rc=0 elapsed=0s
```

**From LuCI.** Open *System → Commands* (`luci-app-commands`) and run a saved
command. Only commands that start with the wrapper leave a syslog line. Check
every saved entry:

```sh
uci show luci | grep '\.command='
```

Each `command` value must start with `/usr/libexec/antminer/run_logged`. An entry
that calls the script directly keeps working but leaves no `luci-command` line;
wrap it by hand:

```sh
uci set luci.@command[0].command="/usr/libexec/antminer/run_logged 'MY: title' /myscripts/my_script.sh"
uci commit luci
```

**In the diagnostic.** `run_diag_board.sh` checks three things: the wrapper is
executable, every `luci.@command` entry starts with it, and a self-test call
(`run_logged diag-selftest /bin/true`) reaches syslog. The lines are:

```text
PASS LuCI commands: /usr/libexec/antminer/run_logged is executable
PASS LuCI commands: all N entries run through run_logged
PASS LuCI commands: wrapper writes to syslog
```

An entry that bypasses the wrapper is printed with its section name:
`FAIL LuCI commands: 1 of 4 entries bypass the logging wrapper: @command[2]`.

**Limits.** `logread` shows the RAM log: the lines are gone after a reboot unless
persistent logging is configured. `logread -f` follows the log live. Commands
typed in the console outside the wrapper are not logged by it.

## 9. NAND install and boot from NAND

The check above only verifies that writing is possible. The install is a separate
step. It needs the image written to an SD card (`build.md`, «Запись на карту»)
and the file `uboot.bin` in the FAT partition. The script refuses `--full` unless
`boot.bin` contains the NAND driver (`OnDie ECC` in the author SPL or
`Micron on-die ECC` in the mainline SPL).

From the board console, booted from the SD card, after clearing the overlay
(section 3):

```sh
firstboot -y && reboot             # run once and wait for the boot to finish
/sbin/nand_install --dry-run       # checks and plan, stamp valid for 10 minutes
/sbin/nand_install --full --yes    # root filesystem to UBI, then five partitions
```

`--full` is the default: the root filesystem into UBI and the five partitions
(`boot`, `uboot`, `uboot_env`, `fpga`, `kernel`). `--system` writes only UBI and
leaves the bootloader untouched. Without `--yes` the script asks for the word
`INSTALL`.

Then:

1. Power off and remove the SD card.
2. Set the boot jumpers to NAND: `0 1 0 0` — **JP2 = 1, JP3 = 0, JP4 = 0**
   (`0` is a shunt on pins 1–2, `1` on pins 2–3). TF Card mode `0 1 0 1` looks
   for the SD card and stops when the card is absent.
3. Power on with the UART terminal running and save the full log (PuTTY:
   `All session output`).
4. Expected: U-Boot reads the bitstream and the kernel from NAND, and the kernel
   mounts the root filesystem from UBI.
5. If the board does not start, restore TF Card mode (`0 1 0 1`), insert the SD
   card, boot from it and send the UART log together with the LED state.

The installer writes the NAND bootloader `uboot.bin`; `u-boot.img` is used only
for booting from the SD card. A steady red LED does not show the failing stage:
it stays lit while the processor has not reached the console.

## 10. Checking the second bootloader copy

The installer writes the bootloader twice: the main copy at the start of the
`uboot` partition (`/dev/mtd1`), the backup at offset `0x140000`. The install
confirms its own read-back; an independent check compares the read data with
the file on the card.

Run it from the SD boot session: the card is mounted at `/mnt/sdcard` and
`uboot.bin` is on its FAT partition. If the card is not mounted, mount it
(the first partition is FAT):

```sh
mkdir -p /mnt/sdcard
mount -t vfat /dev/mmcblk0p1 /mnt/sdcard
```

Checks:

```sh
size=$(wc -c < /mnt/sdcard/uboot.bin | tr -d ' ')
nanddump --omitoob -f /tmp/uboot_copy1.bin -s 0 -l "$size" /dev/mtd1
nanddump --omitoob -f /tmp/uboot_copy2.bin -s 0x140000 -l "$size" /dev/mtd1
cmp /tmp/uboot_copy1.bin /mnt/sdcard/uboot.bin && echo "copy 1: OK"
cmp /tmp/uboot_copy2.bin /mnt/sdcard/uboot.bin && echo "copy 2: OK"
```

`wc -c` gives the file length: the image has no `stat` utility. `--omitoob`
is required: it skips the OOB area, so the page data matches the file byte for
byte. The short `-o` means the opposite in this `nanddump` build — **include**
OOB; with it the comparison differs at the first page boundary (character 2049).

Expected: two lines, `copy 1: OK` and `copy 2: OK`. `nanddump` reads the data
with on-die ECC correction, and it must match the file byte for byte. If `cmp`
printed `differ`, the copy differs or the OOB key is wrong: repeat
`nand_install --full --yes` and check the install log.

## 11. Transferring the log

- Over the network: `scp` from `/tmp` or from `/myscripts` when `--log` points
  there.
- Through the SD card: `mkdir -p /mnt/sd && mount -t vfat /dev/mmcblk0p1 /mnt/sd`,
  then `cp /tmp/run_diag_board.log /mnt/sd/` and `umount /mnt/sd`.
- The UART log is the file the terminal writes; it holds the same output.

## 12. Limits

The check does not cover the FPGA, NAND or electrical levels: those parts are
verified on the real board only, and no action is required. Below is what is not
checked.

- QEMU does not emulate the FPGA or NAND: radio, sound and NAND writing are
  verified on the board only.
- QEMU does not emulate the MIO pull-ups: the buttons may read as pressed, so
  their behaviour is verified on the real board only.
- The sound check confirms the path up to J2 (PDM). The external I2S on
  connector J6 appears only after a custom bitstream is built.
- The diagnostics step does not write to NAND: `nand_install` runs with
  `--dry-run`; the install itself is described above.
- The script checks the software state. It does not measure electrical levels or
  signal edges; a scope is required for that.
- PL LEDs are checked visually, and card detection by `/dev/mmcblk0` appearing.
