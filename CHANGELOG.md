# Журнал изменений

Формат: дата, версия, что изменилось. Раздел версии — источник заметок к релизу
(W-59); машинный блок артефактов подставляет конвейер по маркеру
`<!-- release-artifacts -->`. Языки и происхождение — `release_notes.json`.

## v1.0.1 — 2026-12-03

### OpenWrt для Antminer S9, v1.0.1 (Русский)

> Образ OpenWrt 25.12.6 для контрольной платы Antminer S9 (Zynq-7010).

#### Кратко

Первый публичный выпуск. OpenWrt 25.12.6 не содержит поддержки этой платы:
образ собирается из бэкпорта платы, пакетов автора прошивки и слоя сборки форка.
Плата загружается с карты microSD или из внутренней флеш-памяти NAND; диагностика,
установка системы, кнопки, датчик температуры и карта на ходу входят в образ.
Сборка и проверка образа выполняются автоматически в GitHub Actions.

#### Ключевые изменения

- Поддержка платы Antminer S9 в OpenWrt 25.12.6: Ethernet, NAND, microSD, UART.
- 19 пакетов автора прошивки собраны под `apk`; добавлены `jq` и модули ядра.
- Установка системы во внутреннюю NAND с проверкой каждой записанной секции.
- Диагностика платы одним скриптом с итогом `RESULT: PASS` или `RESULT: FAIL`.
- Температура кристалла XADC и управление кнопками S1 и S2.
- Команды LuCI и события кнопок пишутся в журнал и на UART.
- Кнопки FM-радио и FM-передатчика в LuCI работают через `/dev/mem`.
- SFTP через `dropbear` и пакет `openssh-sftp-server`.
- Диагностика печатает свободное место NAND и проверяет FM и myMPD.
- Проверка звука ставит вердикт по результату воспроизведения.

#### Изменения

##### Новое

- Поддержка платы в OpenWrt 25.12.6: Ethernet, NAND, microSD, консоль UART
  и светодиоды.
- 19 пакетов автора прошивки собраны под `apk`, менеджер пакетов OpenWrt 25.12;
  добавлены `jq`, `kmod-inet-diag` и `kmod-tun`. Полный состав — `fork_changes.md`.
- `nand_install` — установка системы во внутреннюю NAND с пробным запуском
  и проверкой каждой записанной секции чтением.
- `/myscripts/run-diag-board.sh` — диагностика платы одним скриптом с итогом
  `RESULT: PASS` или `RESULT: FAIL`.
- `/myscripts/run-read-temperature.sh` — температура кристалла из встроенного
  АЦП XADC.
- Кнопка S1 — перезагрузка и вход в режим восстановления failsafe; кнопка S2 —
  повторная аренда DHCP.
- Команды LuCI и события кнопок пишутся в журнал и на UART.
- Пакет `openssh-sftp-server`: SFTP работает через `dropbear`, который
  запускает внешний `/usr/libexec/sftp-server`.
- Диагностика печатает свободное место NAND и проверяет FM-радио,
  FM-передатчик и myMPD.

##### Изменено

- Источник звука по умолчанию — myMPD (веб-интерфейс MPD), а не радио.

##### Исправлено

- Карта microSD определяется при загрузке и при вставке или извлечении на ходу;
  диагностика больше не сообщает ложную ошибку определения карты.
- Проверка звука в диагностике больше не сообщает `PASS`, если воспроизведение
  не удалось: формат выбирается из поддерживаемых устройством, вердикт ставится
  по результату `speaker-test`.
- Кнопки FM-радио и FM-передатчика в LuCI работают: в ядре включён `/dev/mem`,
  через который `fmtx` и `fm_radio` пишут в регистры PL.
- Диагностика предупреждает, если оверлей на карте перекрывает
  `/myscripts/run-diag-board.sh` копией прошлой установки.
- Установщик больше не печатает `tr: write error` при проверке сигнатуры
  загрузчика.

##### Удалено

- Изменений нет.

##### Безопасность

- Изменений нет.

#### Совместимость и обновление

Совместимость с прошивкой автора alexsys87/sdr_fm_receiver_zynq_7010
не гарантируется: перенос настроек не поддерживается. Это первый выпуск прошивки
от zevs44/sdr_fm_receiver_zynq_7010. Установка выполняется на чистую карту microSD.

#### Артефакты

<!-- release-artifacts -->

#### Установка

Записать образ на чистую карту microSD (Rufus, Win32 Disk Imager или `dd`) и вставить
в плату. Перемычки JP1–JP4 = `0 1 0 1`: JP2 и JP4 — в положение 1, JP1 и JP3 —
в 0. Установка в NAND —
<https://github.com/zevs44/sdr_fm_receiver_zynq_7010/blob/main/docs/03_nand_install_ru.md>.

#### Проверено и не проверено

**Проверено**

- Сборка и проверки образа в конвейере.
- Загрузка в эмуляторе QEMU с диагностикой: `RESULT: PASS`.
- На реальной плате: загрузка с карты и из NAND, диагностика, установка в NAND,
  кнопки и их события в UART, карта на ходу, температура.

**Не проверено**

- Собственный битстрим FPGA и звук на PCM5102: образ использует штатный битстрим
  автора.
- Воспроизведение звука на поддерживаемом формате: исправленная проверка
  на плате ещё не прогонялась.

#### Лицензия

Исходный проект не имеет лицензии (UNLICENSED): автор сохраняет все права,
права на использование, изменение и распространение его кода не предоставлены.
Этот репозиторий также не предоставляет лицензии; сторонние компоненты
распространяются по своим лицензиям (OpenWrt, ядро Linux), см. `LICENSE`.

#### Происхождение

Форк репозитория автора: <https://github.com/alexsys87/sdr_fm_receiver_zynq_7010>.
Загрузчик и битстрим взяты из релиза автора. Исходный проект не имеет лицензии
(UNLICENSED): автор сохраняет все права, права на использование, изменение
и распространение его кода не предоставлены. Этот репозиторий также не
предоставляет лицензии; исключение — сторонние компоненты, которые
распространяются по своим лицензиям (OpenWrt, ядро Linux), см. `LICENSE`.
Отличия форка — `fork_changes.md`.

#### База сборки

OpenWrt 25.12.6 (<https://github.com/openwrt/openwrt>).

#### Полная история

[Сравнить v1.0.0…v1.0.1](https://github.com/zevs44/sdr_fm_receiver_zynq_7010/compare/v1.0.0...v1.0.1)

---

<a id="english"></a>

### OpenWrt for the Antminer S9, v1.0.1 (English)

> OpenWrt 25.12.6 image for the Antminer S9 control board (Zynq-7010).

#### Summary

The first public release. OpenWrt 25.12.6 does not support this board: the image
is built from a board backport, the firmware author's packages and this fork's
build layer. The board boots from a microSD card or from the internal NAND flash;
diagnostics, installation, buttons, the temperature sensor and card hot-plug are
part of the image. The image is built and checked automatically in GitHub Actions.

#### Key changes

- Antminer S9 board support in OpenWrt 25.12.6: Ethernet, NAND, microSD, UART.
- The author's 19 packages built with `apk`; `jq` and kernel modules are added.
- NAND installation with read-back verification of every written section.
- One-script board diagnostics with `RESULT: PASS` or `RESULT: FAIL`.
- XADC die temperature and S1/S2 buttons.
- LuCI commands and button events are written to the log and the UART.
- FM radio and FM transmitter buttons in LuCI work through `/dev/mem`.
- SFTP through `dropbear` and the `openssh-sftp-server` package.
- Diagnostics report NAND free space and check FM and myMPD.
- The sound check takes its verdict from the playback result.

#### Changes

##### Added

- Board support in OpenWrt 25.12.6: Ethernet, NAND, microSD, UART console and LEDs.
- The author's 19 packages built with `apk`, the OpenWrt 25.12 package manager;
  `jq`, `kmod-inet-diag` and `kmod-tun` are added. The full list is in `fork_changes.md`.
- `nand_install` — installs the system to the internal NAND with a dry run and
  read-back verification of every written section.
- `/myscripts/run-diag-board.sh` — one-script board diagnostics with a
  `RESULT: PASS` or `RESULT: FAIL` verdict.
- `/myscripts/run-read-temperature.sh` — XADC die temperature.
- Button S1 — reboot and failsafe recovery mode; button S2 — DHCP lease renewal.
- LuCI commands and button events are written to the log and the UART.
- The `openssh-sftp-server` package: SFTP works through `dropbear`, which
  runs the external `/usr/libexec/sftp-server`.
- The diagnostics report NAND free space and check FM radio, the FM
  transmitter and myMPD.

##### Changed

- The default audio source is myMPD (the MPD web interface), not the radio.

##### Fixed

- The microSD card is detected at boot and on insertion or removal at runtime;
  diagnostics no longer report a false card-detection error.
- The diagnostics sound check no longer reports `PASS` when playback fails:
  the format is chosen from the formats the device supports, and the verdict
  comes from the `speaker-test` result.
- The FM radio and FM transmitter buttons in LuCI work: the kernel now provides
  `/dev/mem`, which `fmtx` and `fm_radio` use to write the PL registers.
- Diagnostics warn when the card overlay shadows
  `/myscripts/run-diag-board.sh` with a copy from an earlier installation.
- The installer no longer prints `tr: write error` while checking the
  bootloader signature.

##### Removed

- Nothing.

##### Security

- Nothing.

#### Compatibility and upgrade

Compatibility with the firmware from alexsys87/sdr_fm_receiver_zynq_7010 is not
guaranteed: settings migration is not supported. This is the first release from
zevs44/sdr_fm_receiver_zynq_7010. Install to a clean microSD card.

#### Artifacts

<!-- release-artifacts -->

#### Installation

Write the image to a clean microSD card (Rufus, Win32 Disk Imager or `dd`) and insert it
into the board. Jumpers JP1-JP4 = `0 1 0 1`: JP2 and JP4 in position 1, JP1 and
JP3 in 0. NAND installation —
<https://github.com/zevs44/sdr_fm_receiver_zynq_7010/blob/main/docs/03_nand_install.md>.

#### Verification

**Checked**

- The image build and checks in the pipeline.
- A QEMU boot with diagnostics: `RESULT: PASS`.
- On the real board: boot from the card and from NAND, diagnostics, NAND
  installation, buttons and their UART events, card hot-plug and temperature.

**Not checked**

- The project's own FPGA bitstream and sound on the PCM5102: the image uses the
  author's stock bitstream.
- Sound playback in a supported format: the fixed check has not run on the board
  yet.

#### License

The upstream project has no license (UNLICENSED): the author reserves all rights
and grants no right to use, modify or distribute its code. This repository also
grants no license; third-party components keep their own licenses (OpenWrt, the
Linux kernel), see `LICENSE`.

#### Origin

A fork of the author's repository: <https://github.com/alexsys87/sdr_fm_receiver_zynq_7010>.
The bootloader and the bitstream come from the author's release. The upstream
project has no license (UNLICENSED): the author reserves all rights and grants no
right to use, modify or distribute its code. This repository also grants no
license; third-party components keep their own licenses (OpenWrt, the Linux
kernel), see `LICENSE`. The fork delta — `fork_changes.md`.

#### Build base

OpenWrt 25.12.6 (<https://github.com/openwrt/openwrt>).

#### Full history

[Compare v1.0.0…v1.0.1](https://github.com/zevs44/sdr_fm_receiver_zynq_7010/compare/v1.0.0...v1.0.1)
