# Board peripherals

What the Antminer S9 control board (Zynq-7010) carries, what OpenWrt uses, and how
to reach the rest. Sources: the control board schematic (sheet numbers are given
below), the board device tree in this repository, and the FPGA constraints file.

![Antminer S9 control board (Taksun), top view](img/board_antminer_s9.jpg)

Photo by the owner. The table below lists which headers are populated and which
are missing.

**Contents**

- [What is populated](#what-is-populated)
- [PS LEDs](#ps-leds)
- [Buttons](#buttons)
- [Buzzer](#buzzer)
- [XADC](#xadc)
- [Fans](#fans)
- [SD card detect and write protection](#sd-card-detect-and-write-protection)
- [Notes and limits](#notes-and-limits)

## What is populated

| Part | Present | Consequence |
|---|---|---|
| Headers J6, J7, J8 | yes | the external I2S output and the antenna are wired here |
| Headers J1-J5, J9 | no | the J2 (delta-sigma DAC), J4 (FM analog) and J9 (external I2S input) nets have no connector |
| Fan headers FAN5, FAN6 | yes | two fans can be connected |
| Fan headers FAN1-FAN4 | no | marked `FAN HEADER_NC` in the schematic |
| Buttons S1, S2 | yes | reset and IP reporting |
| PS LEDs | three: MIO15, MIO37, MIO38 | controlled by `gpio-leds` |
| PL LEDs | four: M17, M19, L19, F16 | driven by the bitstream |
| Buzzer BZ1 | no | footprint and driver transistor only |

## PS LEDs

Three indicators belong to the PS and appear in `/sys/class/leds`:

| Sysfs name | Pin | Default |
|---|---|---|
| `s9:red:usr` | MIO37 | off |
| `s9:green:usr` | MIO38 | off |
| `s9:red:inner` | MIO15 | off; active-low (`gpios` flag `0x1`) |

The driver is built into the kernel (`CONFIG_LEDS_GPIO=y` in the target
configuration) together with the nodes declared in the device tree. Control from the shell:

```sh
ls /sys/class/leds
echo 1 > /sys/class/leds/s9:green:usr/brightness
```

The same LEDs are available in LuCI under **System → LED Configuration**; the
defaults are written once by `/etc/uci-defaults/98_antminer_leds`.

## Buttons

| Button | Pin | Behavior |
|---|---|---|
| `reset` (S1) | MIO47 | short press reboots; holding 5 s or more performs a factory reset and enters failsafe |
| `ip_get` (S2) | MIO51 | short press renews the DHCP lease on `lan` and logs the address; the event is named `vendor` |

Events are delivered by `gpio-button-hotplug`; the event name comes from the key
code in `linux,code` (`0x198` -> `reset`, `0x168` -> `vendor`), and procd runs
`/etc/rc.button/<event>`. The node label (`ip_get`) is documentation only: the
driver does not read it. Every event is also written to syslog by
`/etc/hotplug.d/button/00_log`. Check:

```sh
logread -f | grep -E 'button|ip-get'
```

Commands started from LuCI are logged by `/usr/libexec/antminer/run_logged`:
`luci-command: start: <name>` and `luci-command: finish: <name> rc=<code>`.

## Buzzer

`BZ1` is a footprint on schematic sheet 4, next to the indicator transistors Q2/Q3
and button S2. Two pads:

| Pad | Net | Meaning |
|---|---|---|
| 1 | through diode D4 (`1N4148`) from the 3.3 V rail | positive terminal |
| 2 | collector of Q1 (`MMBT3904`) | negative terminal, switched to ground |

The base of Q1 is driven through R39 (1 kOhm) from MIO39; C20 (0.1 uF) sits across
the buzzer. Solder an **active** 3.3 V buzzer with two leads. Check the polarity
with a multimeter: the positive pad is the one connected to the cathode of D4.

No rebuild is needed: the node is already in the device tree as an LED-class pin.

```sh
echo 1 > /sys/class/leds/s9:buzzer/brightness
sleep 1
echo 0 > /sys/class/leds/s9:buzzer/brightness
```

A passive transducer needs a square wave, so it requires a PWM core in the
bitstream and the `pwm-beeper` driver instead.

## XADC

The internal ADC gives the die temperature. The node is enabled in the board device
tree; the driver is built into the image.

```sh
cat /sys/bus/iio/devices/iio:device0/name        # xadc
cat /sys/bus/iio/devices/iio:device0/in_temp0_raw
cat /sys/bus/iio/devices/iio:device0/in_temp0_offset
cat /sys/bus/iio/devices/iio:device0/in_temp0_scale
```

The temperature in millidegrees is `(raw + offset) * scale`.

## Fans

Fan control lives in the FPGA: `FAN_PWM` on BANK35_L14P, `FAN_SPEED1..6` on
BANK35_L15P, L15N, L16P, L16N, L17P and L17N (schematic, sheet 6). One PWM output
is shared by all channels, each channel has its own tachometer input. The current
bitstream does not drive them, and there is no Linux interface yet: adding fans
means adding a PWM module and counters to the design.

## SD card detect and write protection

**In short: this is not a defect.** The microSD card is detected at boot and when
inserted or removed at runtime. Write protection is deliberately not connected:
the card is always writable. Below is what was done and why.

### Card detect

The microSD slot tells the processor whether a card is inserted. The signal goes
over MIO46 (`CD_SW`, card detect). The patch
`target_patches/0350_zynq_sd_card_detect.patch` adds this line to the hardware
description (device tree) as `cd-gpios`. Without it the kernel does not know about
the slot switch.

The signal is active low; the patch stores this as `0x1`. It does not need
a separate measurement: the result confirms it. The kernel prints
`sdhci-arasan e0100000.mmc: Got CD GPIO`, the card is registered at boot
(`mmc0:0001 SD16G`) and appears in the log when inserted at runtime
(`mmc0: new high speed SDHC card`). With the opposite level the board would not
boot from this card: the root filesystem is on it.

To roll back, use the previous release image and change `0x1` to `0x0` in the
patch.

### Write protection

The slot's write-protect switch is wired to MIO50 (`CD_WP`), but it is
deliberately not added to the hardware description (`wp-gpios` is not declared).
The reason: in the QEMU emulator this line read as "write protection on", and the
system could not mount the root filesystem read-write. On the real board the card
is writable: `/sys/block/mmcblk0/ro` reads 0. The MIO50 line is not used.

If write protection is needed, add it by a separate patch; the `CD_WP` level then
has to be measured. The recipe is in `target_patches/README.md`.

## Notes and limits

- The board has no USB connector, although the device tree keeps `usb0` enabled
  from the upstream board support.
- The bitstream still generates the J2 and J4 signals, but those headers are not
  soldered: the signals have nowhere to go.
- The four PL LEDs show reception status from the bitstream (stereo lock, station
  found, RDS sync, audio heartbeat); Linux does not control them.
- Everything above was checked against the schematic and the device tree; the
  buzzer footprint is empty, the SD card detect was verified on the board by
  effect (2026-12-01, v1.0.1), and the write-protect line is not used.
