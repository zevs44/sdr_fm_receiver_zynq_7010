# Журнал изменений

Формат: дата, версия, что изменилось. Раздел версии — источник заметок к релизу
(W-59); машинный блок артефактов подставляет конвейер по маркеру
`<!-- release-artifacts -->`. Языки и происхождение — `release_notes.json`.

## v1.0.2 — 2026-12-21

### OpenWrt для Antminer S9, v1.0.2 (Русский)

> Образ OpenWrt 25.12.7 для контрольной платы Antminer S9 (Zynq-7010).

#### Замена выпуска

Заменяет публикацию `v1.0.2` от 2026-11-26, изъятую 2026-11-28: образ не решал
задачу со звуком. Новый образ собран на OpenWrt 25.12.7 из коммита тега, тег
подписан ключом проекта, сборка и проверки в конвейере пройдены заново. Заметки
написаны заново.

#### Кратко

Выпуск образа OpenWrt 25.12.7 для контрольной платы Antminer S9 (Zynq-7010).
OpenWrt 25.12.7 не поддерживает эту плату: в сборке используются доработки платы
из прошивки автора
([alexsys87/sdr_fm_receiver_zynq_7010](https://github.com/alexsys87/sdr_fm_receiver_zynq_7010))
и его 19 пакетов; образ из них собирает этот проект. Система загружается с карты
microSD или из внутренней флеш-памяти NAND. Загрузчик U-Boot 2026.10 собран
из исходников в этом проекте. В образ входят диагностика, установка в NAND,
обработка кнопок, измерение температуры и поддержка SD-карты, вставленной во
время работы. Сборку и проверку образа выполняет GitHub Actions.

#### Ключевые изменения

- База образа — OpenWrt 25.12.7 вместо 25.12.6.
- В LuCI добавлена команда «TEMP: board temperature»: температура кристалла
  из встроенного АЦП XADC.
- Кнопки команд LuCI при первой загрузке добавляются только недостающие:
  на обновлённой системе существующие записи не дублируются.
- Поддержка платы Antminer S9 в OpenWrt 25.12.7: Ethernet, NAND, microSD,
  UART и светодиоды.
- Собственный загрузчик U-Boot 2026.10: загрузка с карты microSD и из NAND.
- Установка системы во внутреннюю NAND с проверкой записанных секций чтением.
- Одна диагностика платы с итогом `RESULT: PASS` или `RESULT: FAIL`.

#### Изменения

##### Новое

- Команда `TEMP: board temperature` в LuCI показывает температуру кристалла
  из встроенного АЦП XADC.

##### Изменено

- Основа образа обновлена до OpenWrt 25.12.7 (была 25.12.6).

##### Исправлено

- Кнопка измерения температуры появляется в LuCI при первой загрузке
  независимо от кнопок диагностики, а уже имеющиеся кнопки команд
  не дублируются.

##### Удалено

- Изменений нет.

##### Безопасность

- Изменений нет.

#### Совместимость и обновление

Совместимость с прошивкой автора alexsys87/sdr_fm_receiver_zynq_7010
не гарантируется: перенос настроек не поддерживается. Установка выполняется
на чистую карту microSD.

#### Артефакты

<!-- release-artifacts -->

#### Установка

Записать образ на чистую карту microSD (Rufus, Win32 Disk Imager или `dd`) и вставить
в плату. Перемычки JP1–JP4 = `0 1 0 1`: JP2 и JP4 — в положение 1, JP1 и JP3 —
в 0. Установка в NAND —
<https://github.com/zevs44/sdr_fm_receiver_zynq_7010/blob/main/docs/03_nand_install_ru.md>.

#### Проверено и не проверено

**Проверено**

- Сборка и проверки образа в конвейере: `01 lint`, `02 build`, `03 qemu smoke`.
- Загрузка в эмуляторе QEMU с диагностикой: `RESULT: PASS`.
- На реальной плате проверен предыдущий образ `b28a4b1` (OpenWrt 25.12.6):
  загрузка с карты и из NAND собственным загрузчиком, диагностика `46/0/2`
  с карты и `43/0/5` из NAND, установка в NAND (37 с, запись проверена
  чтением), кнопки и их события в UART, карта, вставленная во время работы,
  температура, воспроизведение звука.
- Набор evals Канона не прогнан: сценарии проверяют инструменты Стандартов,
  а не образ.

**Не проверено**

- Образ на OpenWrt 25.12.7 на реальной плате: проверка на плате не выполнялась
  (решение владельца 20.12.2026); проверены только сборка и QEMU.
- Собственный битстрим FPGA: образ использует штатный битстрим автора.
- Звук на PCM5102 по аналоговому выходу: проверка ограничена воспроизведением
  на устройстве ALSA.

#### Лицензия

Исходный проект не имеет лицензии (UNLICENSED): автор сохраняет все права,
права на использование, изменение и распространение его кода не предоставлены.
Этот репозиторий также не предоставляет лицензии; сторонние компоненты
распространяются по своим лицензиям (OpenWrt, ядро Linux), см. `LICENSE`.

#### Происхождение

Форк репозитория автора: <https://github.com/alexsys87/sdr_fm_receiver_zynq_7010>.
Битстрим взят из релиза автора; загрузчик — собственная сборка U-Boot 2026.10
(mainline). Отличия форка — `fork_changes.md`.

#### База сборки

OpenWrt 25.12.7 (<https://github.com/openwrt/openwrt>).

#### Полная история

[Сравнить v1.0.1…v1.0.2](https://github.com/zevs44/sdr_fm_receiver_zynq_7010/compare/v1.0.1...v1.0.2)

---

<a id="english"></a>

### OpenWrt for the Antminer S9, v1.0.2 (English)

> OpenWrt 25.12.7 image for the Antminer S9 control board (Zynq-7010).

#### Release replacement

Replaces the `v1.0.2` publication of 2026-11-26, withdrawn on 2026-11-28: the
image did not solve the sound task. The new image is built on OpenWrt 25.12.7
from the tag commit, the tag is signed with the project key, and the pipeline
build and checks were passed again. The notes are written anew.

#### Summary

The OpenWrt 25.12.7 image release for the Antminer S9 control board (Zynq-7010).
OpenWrt 25.12.7 does not support this board: the build uses the board support
from the author's firmware
([alexsys87/sdr_fm_receiver_zynq_7010](https://github.com/alexsys87/sdr_fm_receiver_zynq_7010))
and the author's 19 packages; this project builds the image from them. The system
boots from a microSD card or from the internal NAND flash. The U-Boot 2026.10
bootloader is built from source in this project. The image includes diagnostics,
NAND installation, button handling, temperature measurement and support for an
SD card inserted while the system is running. GitHub Actions builds and checks
the image.

#### Key changes

- The image base is OpenWrt 25.12.7 instead of 25.12.6.
- The LuCI command `TEMP: board temperature` shows the die temperature from the built-in XADC.
- On the first boot the LuCI commands add only missing entries; existing command entries are not duplicated.
- Antminer S9 board support in OpenWrt 25.12.7: Ethernet, NAND, microSD, UART
  and LEDs.
- The project's own U-Boot 2026.10: boots from a microSD card and from NAND.
- NAND installation with read-back verification of every written section.
- One-script board diagnostics with a `RESULT: PASS` or `RESULT: FAIL` verdict.

#### Changes

##### Added

- The LuCI command `TEMP: board temperature` shows the die temperature from the built-in XADC.

##### Changed

- The image base is updated to OpenWrt 25.12.7 (was 25.12.6).

##### Fixed

- The temperature command appears in LuCI on the first boot regardless of the diagnostics commands, and existing command entries are not duplicated.

##### Removed

- Nothing.

##### Security

- Nothing.

#### Compatibility and upgrade

Compatibility with the firmware from alexsys87/sdr_fm_receiver_zynq_7010 is not
guaranteed: settings migration is not supported. Install to a clean microSD card.

#### Artifacts

<!-- release-artifacts -->

#### Installation

Write the image to a clean microSD card (Rufus, Win32 Disk Imager or `dd`) and insert it
into the board. Jumpers JP1-JP4 = `0 1 0 1`: JP2 and JP4 in position 1, JP1 and
JP3 in 0. NAND installation —
<https://github.com/zevs44/sdr_fm_receiver_zynq_7010/blob/main/docs/03_nand_install.md>.

#### Verification

**Checked**

- The image build and checks in the pipeline: `01 lint`, `02 build`, `03 qemu smoke`.
- A QEMU boot with diagnostics: `RESULT: PASS`.
- On the real board, the previous image `b28a4b1` (OpenWrt 25.12.6) was checked:
  boot from the card and from NAND with the project's own bootloader,
  diagnostics `46/0/2` from the card and `43/0/5` from NAND, NAND installation
  (37 s, write verified by read-back), buttons and their UART events, a card
  inserted while the system runs, temperature and sound playback.

**Not checked**

- The OpenWrt 25.12.7 image on the real board: board verification was not
  performed (owner decision 2026-12-20); only the build and QEMU are checked.
- The project's own FPGA bitstream: the image uses the author's stock bitstream.
- Sound on the PCM5102 analog output: the check covers playback on the ALSA
  device only.

#### License

The upstream project has no license (UNLICENSED): the author reserves all rights
and grants no right to use, modify or distribute its code. This repository also
grants no license; third-party components keep their own licenses (OpenWrt, the
Linux kernel), see `LICENSE`.

#### Origin

A fork of the author's repository: <https://github.com/alexsys87/sdr_fm_receiver_zynq_7010>.
The bitstream comes from the author's release; the bootloader is the project's
own build of U-Boot 2026.10 (mainline). The fork delta — `fork_changes.md`.

#### Build base

OpenWrt 25.12.7 (<https://github.com/openwrt/openwrt>).

#### Full history

[Compare v1.0.1…v1.0.2](https://github.com/zevs44/sdr_fm_receiver_zynq_7010/compare/v1.0.1...v1.0.2)

## v1.0.1 — 2026-12-06

### OpenWrt для Antminer S9, v1.0.1 (Русский)

> Образ OpenWrt 25.12.6 для контрольной платы Antminer S9 (Zynq-7010).

#### Замена выпуска

Заменяет публикацию `v1.0.1` от 2026-12-05. Она изъята 2026-12-06: тег стоял
на коммите `4d53352`, а образ был собран из `420205d`. Новый образ собран
из коммита тега `15e47c4` и прошёл проверки заново; в образе уточнено
сообщение диагностики при загрузке с карты. Заметки переписаны: назван автор
прошивки, уточнены разделы загрузки, диагностики и установки.

#### Кратко

Первый публичный выпуск. OpenWrt 25.12.6 не поддерживает эту плату: в сборке
используются доработки платы из прошивки автора
([alexsys87/sdr_fm_receiver_zynq_7010](https://github.com/alexsys87/sdr_fm_receiver_zynq_7010))
и его 19 пакетов; образ из них собирает этот проект. Система загружается с карты microSD или
из внутренней флеш-памяти NAND. Загрузчик U-Boot 2026.10 собран из исходников
в этом проекте. В образ входят диагностика, установка в NAND, обработка кнопок,
измерение температуры и поддержка SD-карты, вставленной во время работы.
Сборку и проверку образа выполняет GitHub Actions.

#### Ключевые изменения

- Поддержка платы Antminer S9 в OpenWrt 25.12.6: Ethernet, NAND, microSD,
  UART и светодиоды.
- Собственный загрузчик U-Boot 2026.10: загрузка с карты microSD и из NAND.
- Установка системы во внутреннюю NAND с проверкой записанных секций чтением.
- Одна диагностика платы с итогом `RESULT: PASS` или `RESULT: FAIL`.

#### Изменения

##### Новое

- 19 пакетов из прошивки автора
  ([alexsys87/sdr_fm_receiver_zynq_7010](https://github.com/alexsys87/sdr_fm_receiver_zynq_7010))
  пересобраны под `apk`, менеджер пакетов OpenWrt 25.12; добавлены `jq`,
  `kmod-inet-diag` и `kmod-tun`. Полный состав — `fork_changes.md`.
- `/myscripts/run_read_temperature.sh` — температура кристалла из встроенного
  АЦП XADC.
- Кнопка S1 — перезагрузка и вход в режим восстановления failsafe; кнопка S2 —
  повторная аренда DHCP.
- Команды LuCI и события кнопок пишутся в журнал и на UART.
- Пакет `openssh-sftp-server`: SFTP работает через `dropbear`, который
  запускает внешний `/usr/libexec/sftp-server`.
- Диагностика проверяет FM-радио, FM-передатчик и myMPD и выводит свободное
  место в NAND.
- Диагностика проверяет звук и выводит результат проверки.

##### Изменено

- Источник звука по умолчанию — myMPD (веб-интерфейс MPD), а не радио.

##### Исправлено

- Карта памяти microSD определяется при загрузке и при подключении или
  извлечении во время работы; диагностика больше не сообщает ложную ошибку
  определения карты.
- Проверка звука больше не сообщает `PASS`, если воспроизведение не удалось:
  формат выбирается из поддерживаемых устройством, итог ставится
  по результату `speaker-test`.
- Кнопки FM-радио и FM-передатчика в LuCI работают: в ядре включён `/dev/mem`,
  через который `fmtx` и `fm_radio` пишут в регистры PL.
- Диагностика предупреждает, если копия `/myscripts/run_diag_board.sh`
  от прошлой установки на карте перекрывает текущий скрипт.
- Установщик больше не печатает `tr: write error` при проверке сигнатуры
  загрузчика.
- Установка в NAND проверяет каждую секцию по строке `Success` и пишет вторую
  копию загрузчика по явному смещению: чтение возвращает записанные данные.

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
- На реальной плате (образ `b28a4b1`): загрузка с карты и из NAND собственным
  загрузчиком, диагностика `46/0/2` с карты и `43/0/5` из NAND, установка
  в NAND (37 с, запись проверена чтением), кнопки и их события в UART, карта,
  вставленная во время работы, температура, воспроизведение звука.
- Набор evals Канона не прогнан: сценарии проверяют инструменты Стандартов,
  а не образ.

**Не проверено**

- Образ `15e47c4` на реальной плате: входной набор тот же, что у проверенного
  `b28a4b1`; отличается только время сборки.
- Собственный битстрим FPGA: образ использует штатный битстрим автора.
- Звук на PCM5102 по аналоговому выходу: проверка ограничена воспроизведением
  на устройстве ALSA.

#### Лицензия

Исходный проект не имеет лицензии (UNLICENSED): автор сохраняет все права,
права на использование, изменение и распространение его кода не предоставлены.
Этот репозиторий также не предоставляет лицензии; сторонние компоненты
распространяются по своим лицензиям (OpenWrt, ядро Linux), см. `LICENSE`.

#### Происхождение

Форк репозитория автора: <https://github.com/alexsys87/sdr_fm_receiver_zynq_7010>.
Битстрим взят из релиза автора; загрузчик — собственная сборка U-Boot 2026.10
(mainline). Отличия форка — `fork_changes.md`.

#### База сборки

OpenWrt 25.12.6 (<https://github.com/openwrt/openwrt>).

#### Полная история

[Сравнить v1.0.0…v1.0.1](https://github.com/zevs44/sdr_fm_receiver_zynq_7010/compare/v1.0.0...v1.0.1)

---

<a id="english"></a>

### OpenWrt for the Antminer S9, v1.0.1 (English)

> OpenWrt 25.12.6 image for the Antminer S9 control board (Zynq-7010).

#### Release replacement

Replaces the `v1.0.1` publication of 2026-12-05. It was withdrawn on 2026-12-06:
the tag pointed to commit `4d53352` while the image was built from `420205d`.
The new image is built from the tag commit `15e47c4` and passed the checks
again; the image now clarifies the diagnostics message when booting from the
SD card. The notes were rewritten: the firmware author is named and the boot,
diagnostics and installation sections are clarified.

#### Summary

The first public release. OpenWrt 25.12.6 does not support this board: the build
uses the board support from the author's firmware
([alexsys87/sdr_fm_receiver_zynq_7010](https://github.com/alexsys87/sdr_fm_receiver_zynq_7010))
and the author's 19 packages; this project builds the image from them. The system boots from a microSD card or from
the internal NAND flash. The U-Boot 2026.10 bootloader is built from source in
this project. The image includes diagnostics, NAND installation, button
handling, temperature measurement and support for an SD card inserted while the
system is running. GitHub Actions builds and checks the image.

#### Key changes

- Antminer S9 board support in OpenWrt 25.12.6: Ethernet, NAND, microSD, UART
  and LEDs.
- The project's own U-Boot 2026.10: boots from a microSD card and from NAND.
- NAND installation with read-back verification of every written section.
- One-script board diagnostics with a `RESULT: PASS` or `RESULT: FAIL` verdict.

#### Changes

##### Added

- The author's 19 packages
  ([alexsys87/sdr_fm_receiver_zynq_7010](https://github.com/alexsys87/sdr_fm_receiver_zynq_7010))
  rebuilt for `apk`, the OpenWrt 25.12 package manager;
  `jq`, `kmod-inet-diag` and `kmod-tun` are added. The full list is in
  `fork_changes.md`.
- `/myscripts/run_read_temperature.sh` — XADC die temperature.
- Button S1 — reboot and failsafe recovery mode; button S2 — DHCP lease renewal.
- LuCI commands and button events are written to the log and the UART.
- The `openssh-sftp-server` package: SFTP works through `dropbear`, which
  runs the external `/usr/libexec/sftp-server`.
- Diagnostics check FM radio, the FM transmitter and myMPD and print the free
  space in NAND.
- Diagnostics check the sound and print the check result.

##### Changed

- The default audio source is myMPD (the MPD web interface), not the radio.

##### Fixed

- The microSD card is detected at boot and when it is inserted or removed while
  the system runs; diagnostics no longer report a false card-detection error.
- The sound check no longer reports `PASS` when playback fails: the format is
  chosen from the formats the device supports, and the verdict comes from the
  `speaker-test` result.
- The FM radio and FM transmitter buttons in LuCI work: the kernel now provides
  `/dev/mem`, which `fmtx` and `fm_radio` use to write the PL registers.
- Diagnostics warn when a copy of `/myscripts/run_diag_board.sh` from an
  earlier installation shadows the current script.
- The installer no longer prints `tr: write error` while checking the
  bootloader signature.
- NAND installation checks every section by the `Success` line and writes the
  second bootloader copy at an explicit offset: read-back returns the written data.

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
- On the real board (image `b28a4b1`): boot from the card and from NAND with
  the project's own bootloader, diagnostics `46/0/2` from the card and `43/0/5`
  from NAND, NAND installation (37 s, write verified by read-back), buttons and
  their UART events, a card inserted while the system runs, temperature and
  sound playback.

**Not checked**

- Image `15e47c4` on the real board: the build inputs are the same as in the
  checked `b28a4b1`; only the build time differs.
- The project's own FPGA bitstream: the image uses the author's stock bitstream.
- Sound on the PCM5102 analog output: the check covers playback on the ALSA
  device only.

#### License

The upstream project has no license (UNLICENSED): the author reserves all rights
and grants no right to use, modify or distribute its code. This repository also
grants no license; third-party components keep their own licenses (OpenWrt, the
Linux kernel), see `LICENSE`.

#### Origin

A fork of the author's repository: <https://github.com/alexsys87/sdr_fm_receiver_zynq_7010>.
The bitstream comes from the author's release; the bootloader is the project's
own build of U-Boot 2026.10 (mainline). The fork delta — `fork_changes.md`.

#### Build base

OpenWrt 25.12.6 (<https://github.com/openwrt/openwrt>).

#### Full history

[Compare v1.0.0…v1.0.1](https://github.com/zevs44/sdr_fm_receiver_zynq_7010/compare/v1.0.0...v1.0.1)
