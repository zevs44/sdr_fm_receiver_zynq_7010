# Board check: the `run-diag-board.sh` diagnostics script

The script collects the state of the Antminer S9 board (Zynq-7010) into a single
log: the system, memory, the user script directory, the device tree, the radio
path, sound, NAND, network and services. Every check prints `PASS`, `FAIL` or
`SKIP`; the summary is the `TOTAL` and `RESULT` lines.

The same script runs on the board and inside QEMU during the build. A user runs
it with the default parameters; the pipeline runs it with `--profile qemu`,
which skips the checks that need the FPGA and NAND.

**Contents**

- [Requirements](#requirements)
- [Checks at a glance](#checks-at-a-glance)
- [Testing a new image on a card that was used before](#testing-a-new-image-on-a-card-that-was-used-before)
- [Running it](#running-it)
- [Reading the output](#reading-the-output)
- [PS LED defaults](#ps-led-defaults)
- [Checking buttons S1 and S2](#checking-buttons-s1-and-s2)
- [Logging of custom commands](#logging-of-custom-commands)
- [NAND install and boot from NAND](#nand-install-and-boot-from-nand)
- [Transferring the log](#transferring-the-log)
- [Role in the build](#role-in-the-build)
- [Updating](#updating)
- [Limits](#limits)

## Requirements

- The `files/` overlay ships the `/myscripts` directory and the
  `/myscripts/run-diag-board.sh` script.
- For the LuCI launch — `luci-app-commands` (included in the image).
- Root rights: the script reads `/proc/mtd`, runs `fw_printenv` and
  `nand_install --dry-run`.

Mode `777` on the directory and the script is set by `uci-defaults` on the first
boot (`/etc/uci-defaults/91_board_scripts`). If the modes are missing, run
`chmod 777 /myscripts /myscripts/run-diag-board.sh`. If the directory already
existed with your own files, the installation leaves them alone: the image ships
only its own `run-diag-board.sh` and never clears the directory.

## Checks at a glance

| Group | Check | Expected result | In QEMU |
|---|---|---|---|
| System | `/etc/openwrt_release` with `DISTRIB_ID` | the OpenWrt version is printed | yes |
| System | root is `squashfs` or `ubifs`; a squashfs image mounts `/rom` and puts an overlay on `/` | read-only root with a writable overlay | yes |
| System | `MemTotal` at least 400 000 kB | 512 MB or 1 GB | yes |
| `/myscripts` | directory exists, mode `777` | a user may write there | yes |
| `/myscripts` | `run-diag-board.sh` present, mode `777` | the script ships in the image | yes |
| Device tree | nodes `axi_i2s_adi@43c00000`, `fm-radio@43c60000`, `sound`, `audio_clock` | addresses match `design_1.bd` | yes |
| Device tree | six NAND partition labels | `boot`, `uboot`, `fpga`, `uboot_env`, `kernel`, `rootfs` | yes |
| Device tree | no `earlyprintk` in `/proc/cmdline` | the spare parameter is gone | yes |
| LEDs | `/sys/class/leds` has `s9:red:usr`, `s9:green:usr`, `s9:red:inner`; all three are off by default | the built-in LED driver bound the DTS nodes; `s9:red:inner` is active-low (DTS flag `0x1`) | `SKIP` |
| Buzzer | `/sys/class/leds/s9:buzzer` exists | the piezo driver pin is declared and driven | `SKIP` |
| XADC | iio device named `xadc` | the internal ADC node is enabled, die temperature is readable | `SKIP` |
| Buttons | the device tree has a `gpio-keys` node; `gpio_button_hotplug` is loaded; `/etc/rc.button/vendor` is executable | `gpio-button-hotplug` delivers `reset` and `vendor` events and every press is logged to syslog and UART | checked |
| LuCI commands | the wrapper is executable, every `luci.@command` entry starts with it, a self-test call reaches syslog | custom commands from the web interface are logged | yes (syslog part `SKIP`) |
| Device tree | `mmc@e0100000` carries `cd-gpios` | the SD detect patch is applied | `SKIP` |
| SD card | `/dev/mmcblk0` exists when a card is inserted | card detection works, `cd-gpios` polarity is correct | `SKIP` |
| LEDs PL | `M17/M19/L19/F16` are driven by the bitstream | observed visually: stereo lock, station, RDS sync, audio heartbeat; commands give no verdict | `SKIP` |
| Radio | `/dev/radio0` | the driver found the FPGA device | `SKIP` |
| Sound | the `audio` card in `/proc/asound/cards` | the ALSA path and `simple-audio-card` are up | `SKIP` |
| Sound, `--sound` | playback of a tone on J2 (PDM) | the stream opens, audio reaches the delta-sigma DAC | `SKIP` |
| NAND | `/proc/mtd` with six labels | the NAND driver and layout are loaded | `SKIP` |
| NAND | `/etc/fw_env.config` and `fw_printenv` | the U-Boot environment is read from `uboot_env` | `SKIP` |
| NAND | `nand_install --dry-run` | sizes match, writing is possible | `SKIP` |
| Network | `eth0` with a DHCP address | the network works | `SKIP` |
| Network | hostname `owrt-zynq7010-XXXX` | the first-boot setup ran | yes |
| Network | `/etc/antminer-mac` | a persistent MAC was created | yes |
| Network | `network.lan.proto = dhcp` | the network configuration was applied | yes |
| Services | `/www/cgi-bin/luci` and `uhttpd` | the web interface is reachable | `SKIP` for the service |
| b4 (optional) | binary, `/etc/b4/b4.json`, init script, `nft_queue` module | b4 is installed and running; `SKIP` when it is not installed | `SKIP` |

## Testing a new image on a card that was used before

Writing a new image does not always remove the overlay: on this board the overlay
lives in the free space of the SD card (`rootfs_data`), and the first boot of the
previous image may have left files there. A file copied into the overlay — for
example `/myscripts/run-diag-board.sh`, which `uci-defaults` changes the mode of —
then hides the new copy from the image, and the log describes a mix of two builds.

Clear the overlay on the board, after the new image has booted from the card:

```sh
firstboot -y && reboot
```

After the reboot the overlay is empty, `uci-defaults` runs again, and the scripts
come from the image. The same command removes the configuration: network settings,
the generated MAC and the hostname are created anew on the first boot of the fresh
overlay.

A card that never held an OpenWrt system does not need this step; running it on an
empty overlay is harmless. Do not run it on a system whose packages and settings
you want to keep.

## Running it

### Over UART

```sh
/myscripts/run-diag-board.sh
```

The output goes to the console and to `/tmp/run-diag-board.log` at the same time.
A UART log (PuTTY, `All session output`) keeps the same text in full.

### Before boot: U-Boot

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

### Over SSH

```sh
ssh root@<board-address> '/myscripts/run-diag-board.sh --log /tmp/run-diag-board.log'
scp root@<board-address>:/tmp/run-diag-board.log ./run-diag-board.log
```

### Over LuCI

`System` → `Commands` → `DIAG: board check` (or `DIAG: board check with
sound`). The buttons are created by `/etc/uci-defaults/91_board_scripts` on the
first boot.

### Parameters

| Parameter | Meaning |
|---|---|
| `--profile board` | the default profile: every check |
| `--profile qemu` | without FPGA and NAND: those groups report `SKIP` |
| `--log <file>` | duplicate the output into a file; default `/tmp/run-diag-board.log` |
| `--sound` | add a 1 kHz tone playback (about 5 seconds) |
| `--full` | add the full `dmesg` and `logread` |
| `-h`, `--help` | short help |

## Reading the output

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

## PS LED defaults

All three PS LEDs are off after the first boot. `s9:red:inner` is wired
active-low; the device tree declares the flag `0x1`, so `brightness=1` turns it
on and `brightness=0` turns it off. The defaults are written once by
`/etc/uci-defaults/98_antminer_leds`.

Read the state of all three LEDs in one loop:

```sh
for led in s9:red:usr s9:green:usr s9:red:inner; do
  echo "$led $(cat /sys/class/leds/$led/brightness)"
done
```

Control one LED at a time: `brightness=1` turns the LED on, `brightness=0` turns
it off. `s9:red:inner` follows the same rule: the kernel inverts the active-low
line, so `1` still means on.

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

## Checking buttons S1 and S2

Both buttons are `gpio-keys` nodes; `gpio-button-hotplug` delivers events and
`/etc/hotplug.d/button/00_log` writes every event to syslog and to the serial
console (`/dev/console`, UART `ttyPS0`). The module does not
create a `/dev/input` device, so `/proc/bus/input/devices` stays empty: the check
verifies the DT node, the loaded module and the handler instead.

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
5. If no `button` lines appear, `run-diag-board.sh` reports
   `FAIL buttons: gpio-keys node is missing` or `FAIL buttons: ...00_log is
   missing`.

## Logging of custom commands

Custom commands run through `/usr/libexec/antminer/run_logged` and leave two
syslog lines: `luci-command: start: <name>` before the command and
`luci-command: finish: <name> rc=<code> elapsed=<seconds>s` after it. The exit
code of the wrapper is the exit code of the command. The wrapper is an image
helper, not a user script; `/myscripts` stays free for user files.

When a command is started from LuCI, the same two lines and the command output
are also printed to the serial console (`/dev/console`): `logd` does not mirror
syslog to UART by itself. A wrapper started from the console does not duplicate
its output.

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

**In the diagnostic.** `run-diag-board.sh` checks three things: the wrapper is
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

## NAND install and boot from NAND

The check above only verifies that writing is possible. The install is a separate
step. It needs the image written to an SD card (`build.md`, "Writing to the card")
and the file `uboot.bin` in the FAT partition. The script refuses `--full` unless
`boot.bin` contains the NAND driver (`OnDie ECC` marker).

From the board console, booted from the SD card:

```sh
/sbin/nand_install --dry-run    # checks and plan, stamp valid for 10 minutes
/sbin/nand_install --yes        # root filesystem to UBI, then five partitions
```

Then:

1. Power off and remove the SD card.
2. Set the boot jumpers to NAND: `0 1 0 0` — **JP2 = 1, JP3 = 0, JP4 = 0**
   (`0` is a shunt on pins 1–2, `1` on pins 2–3). TF Card mode `0 1 0 1` looks
   for the SD card and stops when the card is absent.
3. Power on with the UART terminal running and save the full log (PuTTY:
   `All session output`).
4. Expected lines: the SPL reads U-Boot from NAND at offset `0x80000`; U-Boot
   runs `nandboot` — reads `fpga`, loads the bitstream, reads `kernel`, starts
   the kernel with `ubi.mtd=5`.
5. If the board does not start, restore TF Card mode (`0 1 0 1`), insert the SD
   card, boot from it and send the UART log together with the LED state.

The `nand_install` script writes `uboot.bin` (U-Boot 2016.03, NAND boot commands
baked in) to the `uboot` partition. `u-boot.img` (2025.01) is used only on the
SD FAT partition. A steady red LED does not identify the failing stage:
`PS_MIO37_LED_R` is driven by the PS and stays lit when the PS never reaches the
console.

## Transferring the log

- Over the network: `scp` from `/tmp` or from `/myscripts` when `--log` points
  there.
- Through the SD card: `mkdir -p /mnt/sd && mount -t vfat /dev/mmcblk0p1 /mnt/sd`,
  then `cp /tmp/run-diag-board.log /mnt/sd/` and `umount /mnt/sd`.
- The UART log is the file the terminal writes; it holds the same output.

## Role in the build

Step `03 qemu smoke` boots the built image in QEMU and runs the same script with
`--profile qemu`. The step fails when the log has no `RESULT: PASS`. A release
therefore takes only an image whose diagnostics passed in full; there is no
separate check set for the pipeline.

## Updating

A new check is added to `files/myscripts/run-diag-board.sh` together
with a row in the table above. Scripts in the directory use the `.sh` suffix and
mode `777`. Checks that apply to the board only must report `SKIP` in the `qemu`
profile; otherwise every build starts failing.

## Limits

- QEMU does not emulate the FPGA or NAND: radio, sound and NAND writing are
  verified on the board only.
- QEMU does not emulate the MIO pull-ups: the active-low buttons read as pressed,
  and preinit can enter failsafe mode on the button event. The smoke step clears
  the active-low flag of the `gpio-keys` buttons in its copy of the device tree,
  so the line reads released as on the board; the rest of the tree is unchanged.
  Button behaviour itself is verified on the board only.
- The sound check confirms the path up to J2 (PDM). The external I2S on
  connector J6 appears only after a custom bitstream is built.
- The diagnostics step does not write to NAND: `nand_install` runs with
  `--dry-run`; the install itself is described above.
- Signal levels and edges are not measured by commands — a scope is required.
- PL indicator polarity is observed visually; the SD card detect polarity is proven
  only by the card appearing as `/dev/mmcblk0`.
