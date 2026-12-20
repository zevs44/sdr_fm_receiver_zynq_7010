# Documentation

Reference material for this board and this design. Everything here describes the
**stock** design from the original repository; nothing is a recommendation.

| Document | Language | Contents |
|---|---|---|
| [01_audio_path.md](01_audio_path.md) | English | audio signal paths, external pins, connector pinout, mux control, verification, pitfalls |
| [01_audio_path_ru.md](01_audio_path_ru.md) | Русский | то же на русском |
| [02_rebuild_bitstream.md](02_rebuild_bitstream.md) | English | Vivado installation, license, project edits, build, flashing without JTAG, common errors |
| [02_rebuild_bitstream_ru.md](02_rebuild_bitstream_ru.md) | Русский | то же на русском |
| [03_nand_install.md](03_nand_install.md) | English | writing OpenWrt from the SD card into NAND: safety model, usage, limits |
| [03_nand_install_ru.md](03_nand_install_ru.md) | Русский | то же на русском |
| [04_board_check.md](04_board_check.md) | English | board diagnostics: `/myscripts`, `run_diag_board.sh`, launch over UART, SSH and LuCI, log transfer, QEMU profile |
| [04_board_check_ru.md](04_board_check_ru.md) | Русский | то же на русском |
| [05_board_peripherals.md](05_board_peripherals.md) | English | board peripherals: what is populated, PS LEDs, buttons, buzzer footprint, XADC, fans, SD card switches |
| [05_board_peripherals_ru.md](05_board_peripherals_ru.md) | Русский | то же на русском |

Diagrams live in `docs/img/`. The schematics are self-contained SVG files: no external
fonts, a dark background baked in, so they render the same on light and dark themes
and in any Markdown viewer. `board_antminer_s9.jpg` is a photograph of the board.

Related documents in the repository root:

- [`build.md`](../build.md) — building the OpenWrt image (locally and in CI).
- [`fork_changes.md`](../fork_changes.md) — what this fork changes relative to upstream.
- [`bitstream/README.md`](../bitstream/README.md) — where the bitstream comes from.
- [`technical_notes/README.md`](technical_notes/README.md) — engineering notes on the build: OpenWrt build, build audit, package set, PL DTS nodes, U-Boot.

## Scope and accuracy

The pin tables and signal paths are derived from `design_1.bd`, `sdr_recv.xdc`
and the RTL, and cross-checked against the board datasheet and the Xilinx package
file. They describe one specific design. If you change the design, they stop
being true for your bitstream.

The board is not a general-purpose development board: it was designed as a mining
controller. Treat every pin as unknown until you have verified it on your own
hardware.

## Fork changes

This fork is **the author's repository plus a build layer**. No file of the
original is deleted: `vivado_2023.2/`, all 19 packages and the READMEs stay.
`README.ru.md` is renamed to `README_ru.md` (name rule), and `README.md` gains
a License section and a fixed link. Everything that needed no change is taken
from the author as is — his build has been verified on the board.

**Nine author files are changed** (necessary adaptations only):

| File | Change | Why |
|---|---|---|
| `packages/csdr/Makefile` | version `2019-02-27` -> `2019.02.27` | apk in OpenWrt 25.12 rejects versions with several dashes |
| `packages/kmod-zynq-fm-radio/src/zynq_fm_radio.c` | `no_llseek` -> `ZYNQ_FM_NO_LLSEEK` macro | the function was removed in kernel 6.0 |
| `packages/luci-app-mympd/Makefile` | comment about the `/etc/init.d/mpd` conflict | apk treats the conflict as an error, not a warning |
| `packages/luci-app-audiosrc/` (config, init script, rpcd, view) | default audio source `mympd` instead of `radio` | playback from myMPD is the main scenario on this board; the user's own choice is kept, only the initial value changes |

**Added** (a build layer unrelated to the author's design): OpenWrt patches,
configuration, CI, documentation, the author's bitstream, the project's own
U-Boot 2026.10 (`bootloader/mainline/`, default) with the author pair kept for
recovery, and the `nand-install` package.

`nand_install` is the **author's idea**: a script from his second project
`Antminer_S9_OpenWRT`. We kept the write order and extended it with signature
and size checks, a dry-run stamp, word confirmation, `flock`, a log and
read-back verification.

The bitstream in `bitstream/` is the stock one from the author's release. Our
own build (I2S output on J6, antenna and FM transmitter on J8) is not part of
this repository: it is built locally in Vivado, see `docs/02_rebuild_bitstream*.md`.
