# Журнал изменений

Формат: дата, версия, что изменилось. Раздел версии — источник заметок к релизу
(W-59); машинный блок артефактов подставляет конвейер по маркеру
`<!-- release-artifacts -->`. Языки и происхождение — `release_notes.json`.

## v1.0.1 — 2026-12-02

### Русский — OpenWrt для Antminer S9, v1.0.1

> Образ OpenWrt 25.12.6 для Antminer S9 (Zynq-7010): диагностика платы,
> установка в NAND, работа с картой microSD на ходу.

#### Кратко

Выпуск добавляет инструменты проверки, скрипт чтения температуры и журналирование
команд LuCI и кнопок в UART. Определение карты microSD исправлено: карта видна
и при загрузке, и при вставке на ходу. Установка в NAND проверяет запись чтением.

#### Изменения

##### Новое

- Пакет `jq`.
- Модули ядра `kmod-inet-diag` и `kmod-tun`.
- `/myscripts/run-read-temperature.sh` — чтение температуры XADC.
- Команды LuCI пишут строки `start` и `finish` в syslog через `run_logged`.
- События кнопок S1 и S2 дублируются в UART (`/dev/console`).

##### Изменено

- `nand_install` проверяет каждую записанную секцию чтением.
- Диагностика собирает свойства узла SDHCI со всех включённых узлов дерева.
- Проверка образа сверяет манифест, список пакетов и опции ядра.
- К релизу прикладываются контрольная сумма и размер образа.

##### Исправлено

- Ложный `FAIL` определения карты, когда в дереве есть выключенный `sdhci1`.
- Полярность `cd-gpios`: карта определяется при вставке и извлечении на ходу.
- Карта в QEMU больше не только для чтения из-за `wp-gpios`.
- Замечания `actionlint` в конвейере сборки.

##### Удалено

- Изменений нет.

##### Безопасность

- Изменений нет.

#### Совместимость и обновление

Обновление с версии v1.0.0: заменить образ на карте microSD; настройки в оверлее
сохраняются. На уже установленной системе перед проверкой выполнить `firstboot -y`:
старая копия скрипта в оверлее перекрывает новую. В образах до этого выпуска
диагностика даёт ложный `FAIL` определения карты.

#### Артефакты

<!-- release-artifacts -->

#### Установка

Записать образ на карту microSD (Rufus, Win32 Disk Imager или `dd`), вставить
в плату. Перемычки JP1–JP4 = `0 1 0 1` (TF Card: JP2 = 1, JP4 = 1); значение
`0 0 0 0` — Cascade JTAG, с ним плата с карты не загрузится. Установка в NAND —
`docs/03_nand_install.md`.

#### Проверено и не проверено

Проверено: статические проверки образа, манифест и опции ядра, загрузка в QEMU
с диагностикой (`RESULT: PASS`). Тот же набор файлов продукта проверен на плате:
три прогона диагностики, установка в NAND с проверкой чтением, загрузка без карты,
кнопки, карта на ходу. Не проверено: собственный битстрим FPGA и звук на PCM5102,
запись событий кнопок в UART на этом образе.

#### Происхождение

Форк репозитория автора: <https://github.com/alexsys87/sdr_fm_receiver_zynq_7010>.
Загрузчик и битстрим взяты из релиза автора. Лицензия — UNLICENSED (все права
сохранены), см. `LICENSE`. Отличия форка — `fork_changes.md`. База сборки —
OpenWrt 25.12.6 (<https://github.com/openwrt/openwrt>).

#### Полная история

[Сравнить v1.0.0…v1.0.1](https://github.com/zevs44/sdr_fm_receiver_zynq_7010/compare/v1.0.0...v1.0.1)

---

<a id="english"></a>

### English — OpenWrt for the Antminer S9, v1.0.1

> OpenWrt 25.12.6 image for the Antminer S9 (Zynq-7010): board diagnostics,
> NAND installation, and a microSD card that works while the system runs.

#### Summary

This release adds verification tools, a temperature reader, and logging of LuCI
commands and button events to the UART. SD card detection is fixed: the card is
seen both at boot and when inserted at runtime. NAND installation now verifies
every written section by reading it back.

#### Changes

##### Added

- The `jq` package.
- Kernel modules `kmod-inet-diag` and `kmod-tun`.
- `/myscripts/run-read-temperature.sh` — reads the XADC temperature.
- LuCI commands write `start` and `finish` lines to syslog through `run_logged`.
- Events of buttons S1 and S2 are mirrored to the UART (`/dev/console`).

##### Changed

- `nand_install` reads back every written section to verify it.
- Diagnostics collect SDHCI properties from all enabled device tree nodes.
- The image check verifies the manifest, the package list and the kernel options.
- The release ships a checksum and the image size.

##### Fixed

- A false `FAIL` on card detection when the device tree contains a disabled `sdhci1`.
- The `cd-gpios` polarity: the card is detected on insert and on removal at runtime.
- The QEMU card is no longer read-only because of `wp-gpios`.
- `actionlint` findings in the build pipeline.

##### Removed

- Nothing.

##### Security

- Nothing.

#### Compatibility and upgrade

Upgrade from v1.0.0: replace the image on the microSD card; overlay settings are
preserved. On an already installed system run `firstboot -y` before checking: the
old copy of the script in the overlay shadows the new one. Images older than this
release report a false `FAIL` on card detection.

#### Artifacts

<!-- release-artifacts -->

#### Installation

Write the image to a microSD card (Rufus, Win32 Disk Imager or `dd`) and insert it
into the board. Jumpers JP1-JP4 = `0 1 0 1` (TF Card: JP2 = 1, JP4 = 1); the value
`0 0 0 0` is Cascade JTAG and the board will not boot from the card with it. NAND
installation — `docs/03_nand_install.md`.

#### Verification

Checked: static image checks, the manifest and kernel options, and a QEMU boot with
diagnostics (`RESULT: PASS`). The same set of product files was checked on the board:
three diagnostic runs, NAND installation with read-back verification, boot without
the card, buttons, and the card inserted at runtime. Not checked: the project's own
FPGA bitstream and sound on the PCM5102, and button events in the UART on this image.

#### Origin

A fork of the author's repository: <https://github.com/alexsys87/sdr_fm_receiver_zynq_7010>.
The bootloader and the bitstream come from the author's release. License — UNLICENSED
(all rights reserved), see `LICENSE`. The fork delta — `fork_changes.md`. Build base —
OpenWrt 25.12.6 (<https://github.com/openwrt/openwrt>).

#### Full history

[Compare v1.0.0…v1.0.1](https://github.com/zevs44/sdr_fm_receiver_zynq_7010/compare/v1.0.0...v1.0.1)