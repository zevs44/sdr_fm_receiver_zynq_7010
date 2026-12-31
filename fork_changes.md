# Отличия форка от исходного репозитория

> **Форк:** https://github.com/zevs44/sdr_fm_receiver_zynq_7010
> **Родитель:** https://github.com/alexsys87/sdr_fm_receiver_zynq_7010

Это описание **текущей разницы** между двумя репозиториями, а не история
разработки: что взято у автора, что изменено и что добавлено. Форк содержит
только дельты и специфику под свои требования.

**Содержание**

- [Коротко](#коротко)
- [1. Взято у автора без изменений](#1-взято-у-автора-без-изменений)
- [2. Изменённые файлы автора](#2-изменённые-файлы-автора)
- [3. Добавленный слой сборки OpenWrt](#3-добавленный-слой-сборки-openwrt)
- [4. Добавленные пакеты](#4-добавленные-пакеты)
- [5. Специфика под PCM5102 (вне этого репозитория)](#5-специфика-под-pcm5102-вне-этого-репозитория)
- [6. Что не меняется](#6-что-не-меняется)
- [7. Как посмотреть различия](#7-как-посмотреть-различия)

## Коротко

Форк = **репозиторий автора + слой сборки OpenWrt 25.12 + специфика под
PCM5102**. Ни один файл автора не удалён. Всё, что не требовало изменений,
взято у автора как есть: его сборка проверена на плате.

## 1. Взято у автора без изменений

| Что | Откуда |
|---|---|
| Проект Vivado: блок-дизайн, RTL, IP, `sdr_recv.xdc` | `vivado_2023.2/` |
| Все 19 пакетов | `packages/` (изменены девять файлов — раздел 2) |
| Описание проекта | `README.md`, `README_ru.md` (переименован из `README.ru.md`) |
| Загрузчик `boot.bin`, `u-boot.img`, `uboot_env.bin` | пара автора в `bootloader/author/`; пара mainline — собственная сборка |
| Штатный битстрим | релиз автора, `bitstream/system.bit.gz` |

В репозитории автора бинарных файлов нет, поэтому загрузчик и битстрим взяты
из его релиза и лежат в форке с описанием происхождения и контрольными
суммами.

## 2. Изменённые файлы автора

| Файл | Изменение | Причина |
|---|---|---|
| `packages/csdr/Makefile` | версия `2019-02-27` → `2019.02.27`, исходная дата в `PKG_SOURCE_DATE` | apk в OpenWrt 25.12 отвергает версии с несколькими дефисами |
| `packages/kmod-zynq-fm-radio/src/zynq_fm_radio.c` | `no_llseek` → макрос `ZYNQ_FM_NO_LLSEEK` (`noop_llseek` на ядре ≥ 6.0) | в Linux 6.0 функция удалена |
| `packages/luci-app-mympd/Makefile` | уточнён комментарий о конфликте `/etc/init.d/mpd` | под apk конфликт двух пакетов на один путь — ошибка установки, а не предупреждение |
| `packages/luci-app-audiosrc/` (`root/etc/config/audiosrc`, `init.d`, rpcd, view) | исходный выбор источника — `mympd` вместо `radio` | на этой плате основной сценарий — воспроизведение из myMPD; выбор пользователя сохраняется, меняется только исходное значение |

## 3. Добавленный слой сборки OpenWrt

### 3.1 Патчи к дереву OpenWrt (`target_patches/`)

| Патч | Что делает | Зачем |
|---|---|---|
| `0001_openwrt_backport_antminer_s9.patch` | бэкпорт поддержки платы из upstream: `board.d/02_network`, устройство в `image/Makefile`, два DTS-патча. Изменения `uboot-zynq` исключены — загрузчик поставляется готовым; что именно исключено, см. §3.1.1 | в ветке 25.12 платы нет |
| `0200_zynq_sdcard_bitstream_and_uenv.patch` | в `Build/zynq-sdcard` файлы FAT берутся из нашей папки `antminer/`: `boot.bin`, `u-boot.img`, `uEnv.txt`, плюс `system.bit.gz` и `uboot_env.bin`; переменные образа объявлены в `DEVICE_VARS` | штатный образ не грузит битстрим и наш `uEnv.txt` |
| `0300_zynq_antminer_s9_pl.patch` | узлы PL в DTS: `axi_i2s_adi@43c00000`, `fm-radio@43c60000`, `audio_clock`, `sound` | без узлов нет `/dev/radio0` и ALSA-карты |
| `0310_zynq_antminer_s9_nand.patch` | таблица разделов NAND в DTS (`boot`, `uboot`, `fpga`, `uboot_env`, `kernel`, `rootfs`), раскладка автора | без меток `/proc/mtd` пуст и `nand_install` не находит разделы |
| `0320_zynq_antminer_s9_led.patch` | третий индикатор PS в DTS: `s9:red:inner` на MIO15 (у автора — `Red LED (inside)`); вместе со встроенным драйвером (`CONFIG_LEDS_GPIO=y`) даёт `/sys/class/leds` и страницу LuCI | бэкпорт объявляет только два индикатора, третий пин на плате есть |
| `0330_zynq_antminer_s9_input.patch` | кнопки `reset` (MIO47, ключ `0x198`) и `ip_get` (MIO51, ключ `0x168` — `KEY_VENDOR`) как `gpio-keys`, зуммер MIO39 как `s9:buzzer`, узел `adc` включён | кнопки и зуммер распаяны на плате, но не были объявлены; XADC даёт температуру кристалла. Имя события `gpio-button-hotplug` берёт из `linux,code`, а не из `label`: `0x168` даёт `vendor`, поэтому хендлер — `/etc/rc.button/vendor` |
| `0340_zynq_disable_input_keys.patch` | выключает `CONFIG_KEYBOARD_GPIO` и `CONFIG_KEYBOARD_GPIO_POLLED` в конфиге цели | иначе встроенный драйвер забирает узел `gpio-keys` и `gpio-button-hotplug` не получает событий |
| `0345_zynq_led_triggers.patch` | включает в конфиге ядра `LEDS_TRIGGER_DEFAULT_ON`, `TIMER`, `HEARTBEAT` | триггеров нет в конфиге цели, а пакетов для них в 25.12 не существует: без них индикаторы не включаются по умолчанию |
| `0350_zynq_sd_card_detect.patch` | `cd-gpios` (MIO46) в узле `sdhci0` | определение карты разведено на PS; `wp-gpios` не объявлен: в QEMU линия читалась как защита записи и корень не монтировался |
| `0400_zynq_nand_feature.patch` | добавляет признак `nand` в `FEATURES` цели | открывает штатные `ubi-utils`/`nand-utils`, скрытые за `@NAND_SUPPORT` |
| `0500_zynq_sound_config.patch` | включает в конфиге ядра `CONFIG_SOUND` и `CONFIG_SND*`: ALSA SoC, ADI AXI-I2S, simple-card, SPDIF | без `CONFIG_SOUND` kconfig отбрасывает все `SND*` без сообщения об ошибке — звука в образе нет |
| `0600_zynq_nand_config.patch` | включает `CONFIG_MTD_RAW_NAND`, `CONFIG_MTD_NAND_PL35X`, `CONFIG_PL353_SMC`, `CONFIG_MTD_UBI`, `CONFIG_UBIFS_FS` | драйвер NAND скрыт за `MTD_RAW_NAND`; без UBI/UBIFS `nand_install` не смонтирует том |

#### 3.1.1. Что исключено из `uboot-zynq`

Upstream-коммит `e050bb7` добавляет в OpenWrt две вещи для этой платы:

- `package/boot/uboot-zynq/Makefile` — цель `U-Boot/antminer-s9` с
  `UBOOT_CONFIG := bitmain_antminer_s9`, чтобы собирать U-Boot из исходников;
- `patches/120-antminer-s9-restore-sdboot-capability.patch` — переменные
  окружения `scriptaddr`, `loadbootenv`, `importbootenv`, `preboot` и `sdboot`
  в `include/configs/bitmain_antminer_s9.h`: импорт `uEnv.txt` с SD и загрузка
  `fit.itb` командой `bootm`.

В форке оба пакета исключены: загрузчик берётся из `bootloader/`. Вариант
`mainline` — собственная сборка U-Boot 2026.10 (`081_component_uboot.yml`), вариант
по умолчанию. Пара автора (`bootloader/author/u-boot.img`,
`bootloader/author/uboot.bin`) остаётся для восстановления. Функционально
загрузка с SD уже есть: U-Boot 2025.01-OpenWrt читает `uEnv.txt` с FAT и грузит
FIT; NAND-загрузчик 2016.03 читает своё окружение из `uboot_env`.

Что даёт сборка U-Boot из upstream, если её включить: воспроизводимость без
готового бинарника, upstream-исправления и возможность задать окружение по
умолчанию. Цена — своя сборка, конфиг `bitmain_antminer_s9` и отдельная
проверка NAND: патч 120 добавляет только SD-загрузку, драйвер NAND и `bootcmd`
нужно сохранить.

### 3.2 Конфигурация и файлы образа

- `configs/zynq_antminer_s9.config` — цель `zynq/generic`, устройство
  `bitmain_zynq-antminer-s9`, squashfs, пакеты автора и необходимые дополнения
  (LuCI с темой и TLS, `i2c-tools`, `mympd`, `nand-install`, утилиты mtd/ubi,
  `jq` для разбора JSON, `kmod-leds-gpio` с триггерами `default-on` и `netdev`,
  `kmod-gpio-button-hotplug`, `kmod-inet-diag` и `kmod-tun` для podkop).
- `files/uEnv.txt` — загрузочное окружение U-Boot: `fpga loadb` и
  `clk_ignore_unused`.
- `files/etc/uci-defaults/99_antminer_setup` — первичная настройка при первой
  загрузке: сеть, IPv6, время, MAC и hostname (раздел 3.6).
- `files/etc/fw_env.config` — где `fw_printenv` ищет окружение U-Boot: раздел
  NAND `uboot_env` (`/dev/mtd3`) двумя копиями по 128 Кб, смещения `0x0` и
  `0x20000`. Без файла `uboot-envtools` (входит в `DEFAULT_PACKAGES` цели)
  печатает ошибки в журнал.
- `files/myscripts/run_diag_board.sh` — диагностика платы в каталоге
  `/myscripts`. Файлы кладутся в образ оверлеем `files/`; права `0777` на
  каталог и скрипты ставит uci-defaults при первой загрузке
  (`91_board_scripts` перечисляет `run_diag_board.sh`, `run_b4_prereqs.sh`
  и `run_read_temperature.sh`), в образе они не выставляются (разбор режимов
  на сборке хрупок, а в рантайме права проверяет сама диагностика). Если
  uci-defaults не сработал — `chmod 777 /myscripts` на плате. Установка только
  добавляющая: файлы пользователя не удаляются.
- `files/myscripts/run_read_temperature.sh` — температура кристалла из
  IIO-устройства `xadc`: читает `in_temp0_raw`, `in_temp0_offset` и
  `in_temp0_scale`, печатает `XADC: die temperature <значение> C`. Тот же
  расчёт, что в `docs/05_board_peripherals.md`; код возврата `1`, если
  устройства `xadc` в системе нет.
- `files/etc/uci-defaults/91_board_scripts` — кнопки `DIAG: board check`
  и `DIAG: board check with sound` в LuCI и повторная проверка прав каталога
  и трёх скриптов `/myscripts`.
- `files/usr/libexec/antminer/run_logged` — служебная обёртка команд LuCI:
  пишет `luci-command: start|finish` в syslog и на UART. Это файл образа, а не
  пользовательский скрипт; `/myscripts` остаётся для файлов пользователя.
- `.openwrt-version` — единственный источник версии OpenWrt.

### 3.3 Скрипты

| Скрипт | Назначение |
|---|---|
| `scripts/apply.sh` | накладывает патчи (с проверкой), копирует загрузчик/битстрим/`uEnv.txt`, копирует `files/etc`, `files/usr` и `files/myscripts` в корневую файловую систему, подключает фид автора, ставит все фиды, применяет исправления конфликтов из `configs/upstream_fixes.txt` (дубль `/etc/init.d/mpd`), применяет конфиг и `defconfig` |
| `scripts/check_config.sh` | сверяет запрошенный конфиг с итоговым (пакеты, которые `defconfig` исключил) и проверяет обязательные опции ядра в `target/linux/<цель>/config-6.*` (имя файла ищется шаблоном с версионной сортировкой — переживает смену версии ядра) |
| `scripts/check_packages.sh` | проверяет, что каждый пакет из `configs/required_packages.txt` есть в индексе фидов, — до `defconfig` |
| `scripts/verify_image.sh` | проверяет образ: разделы, файлы FAT, сигнатуры, содержимое rootfs, узлы PL и разделы NAND в DTB, `/sbin/nand_install`, скрипты `/myscripts`, первичную настройку, `/etc/fw_env.config` |
| `scripts/update_expected_artifacts.sh` | пересчитывает `scripts/expected_artifacts.sha256` по загрузчику, битстриму и `uEnv.txt`; убирает ручное обновление хешей |
| `scripts/lib/project.sh`, `scripts/project_env.sh` | загрузчик констант `configs/project.env`, разбор цели/подцели, значение ключа конфига Компонента, выгрузка констант в шаг конвейера (`--github-output`, `--github-env`, `--get`) |
| `configs/upstream_fixes.txt` | справочник исправлений конфликтов с исходным репозиторием OpenWrt (`replace_line`): данные для шага `3c` `apply.sh`; при смене исходного репозитория правится файл, а не скрипт |
| `configs/dts_makefile_seed.txt` | заготовка `Makefile` DTB из исходного репозитория для проверки стека ядровых патчей |
| `scripts/lib/retry.sh` | общий `gh_retry` для шагов конвейера и скриптов: до трёх попыток, повтор только временных сетевых сбоев, 5xx и 429 (WF-026) |
| `scripts/check_kernel_config.sh`, `scripts/check_patch_layer.sh`, `scripts/check_packages.sh` | проверки итогового конфига ядра, слоя патчей и наличия пакетов в фидах |
| `scripts/fetch_uboot_component.sh` | выбор и проверка пары загрузчика из релиза Компонента по SHA-256 и размеру |
| `scripts/fit.sh`, `scripts/partitions.sh` | разбор FIT-образа и таблицы разделов в одном месте |
| `scripts/watch_upstream.js` | сверка закреплённой версии OpenWrt с тегами исходного репозитория и проверка стека патчей на новом теге |
| `scripts/qemu_smoke.sh` | загружает образ в QEMU (`xilinx-zynq-a9`), ждёт init, затем через консоль запускает `/myscripts/run_diag_board.sh --profile qemu` и требует `RESULT: PASS` |
| `scripts/expected_artifacts.sha256` | контрольные суммы загрузчика, битстрима и `uEnv.txt` |

### 3.4 CI (GitHub Actions)

| Workflow | Назначение |
|---|---|
| `010_build.yml` | единый конвейер из четырёх пронумерованных шагов: `01 lint` → `02 build` → `03 qemu smoke` → `04 release`. Шаги связаны зависимостями (`build` после `lint`; `release` — `needs: qemu` c условием `!cancelled()`, потому что на теге шаги 02–03 пропущены). Сборка образа (линт, проверки входов и конфига, `make -k world`, диагностика падений, проверка образа, QEMU, артефакты), QEMU-проверка в том же прогоне без пересборки и публикация GitHub Release по тегу `v*` из успешного прогона (файл образа, SHA-256, список изменений). Шаг `03 qemu smoke` запускает диагностику платы и валит прогон без `RESULT: PASS` — релиз берёт только проверенный образ. Тег — версия образа проекта (`vX.Y.Z`), версия OpenWrt выводится разделом «База сборки» заметок |
| `270_cleanup_runs.yml` | копия шаблона Канона (собирается `workflow_render.js` по `workflows.json`): раз в сутки запускает чистку истории через `cleanup.js` Канона — успешные и упавшие прогоны 14 дней, шум 5 (RT-004); сохраняются прогоны по тегам, текущий прогон, последний прогон каждого итога и прогоны из строк `Source-Run` в телах релизов |
| `273_cleanup_artifacts.yml` | копия шаблона Канона: раз в сутки чистит артефакты прогонов (окно 14 дней) и версии Компонентов (последние 2 на вид) через `cleanup.js` Канона |
| `050_auto_tag.yml` | после успешной сборки на `main` читает версию из `CHANGELOG.md`, создаёт тег через API и запускает публикацию (`04 release`). Тег не запускает пересборку; если тег уже существует, публикация пропускается |
| `030_recheck_image.yml` | ручная перепроверка готового образа: берёт артефакт `sdcard-*` из указанного прогона и запускает `scripts/qemu_smoke.sh` из текущей ветки. Нужна, когда изменились проверки, а пересобирать образ не требуется; конвейер не затрагивает |
| `201_inspect_artifact.yml` | ручной осмотр образа из прогона: права и состав `rootfs` |
| `162_structure_check.yml` | копия шаблона Канона: проверка структуры до слияния на pull request и вручную |
| `081_component_uboot.yml` | сборка пары mainline U-Boot 2026.10 из `uboot_src` и публикация Компонента — релиз `uboot-mainline-<коммит>` с архивом, `sha256sums`, `component-ref.txt`; `010 build` скачивает пару по SHA-256 из `configs/uboot_component.env` |
| `272_watch_upstream.yml` | проектная копия шаблона Канона (собирается теми же шагами, плюс расширение §157): раз в сутки сверяет `.openwrt-version` с тегами OpenWrt, открывает Issue `[update]`, проверяет стек патчей, один раз запускает `010 build` для публичного репозитория, после успеха закрепляет версию и закрывает Issue |

### 3.5 Документация

- `docs/` — аудиопотоки, распиновка колодок, пересборка битстрима, установка
  в NAND, проверка платы (`04_board_check.md` и `.ru.md`): индикаторы — цикл
  по всем трём и управление по одиночке, кнопки, логирование пользовательских
  команд из консоли и LuCI — на английском и русском;
- `build.md` — сборка образа и проверки;
- `fork_changes.md` — этот документ.

### 3.6 Первичная настройка при загрузке

Скрипт `files/etc/uci-defaults/99_antminer_setup` попадает в образ и
выполняется один раз при первой загрузке, после чего OpenWrt удаляет файл.

| Что настраивается | Значение |
|---|---|
| Сеть | единственный интерфейс `eth0` по DHCP; `wan`, `wan6`, `br-lan` и все `device` удалены и созданы заново; `packet_steering = 1` (два ядра) |
| IPv6 | выключен: `dhcpv6`, `ra`, `ula_prefix`, `delegate`; служба `odhcpd` отключена |
| Время | `Europe/Moscow`, `MSK-3`; NTP-серверы заданы явно: `0.ru.pool.ntp.org`, `1.ru.pool.ntp.org`, `0.europe.pool.ntp.org` |
| MAC | локально администрируемый (`02:…`), генерируется при первой загрузке, хранится в `/etc/antminer-mac` |
| Hostname | `owrt-zynq7010-XXXX`, где `XXXX` — последние 4 шестнадцатеричных знака MAC |
| Кнопка `ip_get` | `files/etc/rc.button/vendor`: короткое нажатие обновляет аренду DHCP на `lan` и пишет адрес в журнал. Имя файла — событие `vendor` (ключ `0x168`), метка узла `ip_get` остаётся справочной |
| Логирование команд LuCI | `files/usr/libexec/antminer/run_logged` — служебная обёртка, пишет `luci-command: start/finish` в syslog и на UART; через неё идут и команды DIAG, и команды `nand_install` (`packages/nand-install/files/etc/uci-defaults/90-nand-install`). В `/myscripts` обёртка не живёт: это пользовательский каталог |
| Скрипты `/myscripts` | `files/etc/uci-defaults/91_board_scripts` ставит `0777` каталогу и трём скриптам: `run_diag_board.sh`, `run_b4_prereqs.sh`, `run_read_temperature.sh`; чужие файлы не трогаются |
| Список фидов APK | `files/etc/uci-defaults/95_antminer_feeds` убирает локальный фид `antminer` из репозиториев: его адрес `downloads.openwrt.org/.../antminer` не существует, и `apk update` завершался ошибкой |
| Светодиоды PS | `files/etc/uci-defaults/98_antminer_leds` выключает все три индикатора (`s9:red:usr`, `s9:green:usr`, `s9:red:inner`, trigger `none`); включение — командой или через LuCI |
| nano | `files/etc/nanorc`: `multibuffer`, `constantshow`, подсветка из `/usr/share/nano/*.nanorc`; нумерация строк выключена и включается `Alt+N` |
| Оболочка | `files/etc/profile.d/antminer.sh`: `EDITOR`, `PAGER`, `TERM` только при пустом значении, история для bash, цветные `grep`/`diff`/`ip`/`bridge` при поддержке утилитой; пакеты `grep`, `diffutils`, `less`, `ip-full`, `ip-bridge` |

Проверка на плате: `uci show network`, `uci get system.@system[0].hostname`,
`cat /etc/antminer-mac`, `ip -4 addr show eth0`.

### 3.7 Проверка в конвейере и обновление диагностики

Шаг `03 qemu smoke` конвейера загружает собранный образ в QEMU и запускает
`/myscripts/run_diag_board.sh` с профилем `qemu`. Шаг завершается ошибкой, если
в журнале нет `RESULT: PASS`; поэтому релиз берёт только образ, диагностика
которого прошла целиком. Отдельного набора проверок для конвейера нет.

Новая проверка добавляется в `files/myscripts/run_diag_board.sh` и в таблицу
`docs/04_board_check.md` (и его русскую копию). Скрипты каталога `/myscripts`
имеют расширение `.sh` и права `777`. Проверки, применимые только к плате,
в профиле `qemu` дают `SKIP`; иначе сборка будет завершаться ошибкой на каждом
образе.

Слой сборки забирает `bitstream/system.bit.gz` и кладёт его в FAT-раздел
образа; порядок — `build.md`, описание каталога — `bitstream/README.md`.

## 4. Добавленные пакеты

### `nand-install`

Установка OpenWrt с SD-карты во внутреннюю NAND: `/sbin/nand_install`.

**Идея автора** — скрипт из его второго проекта
[`Antminer_S9_OpenWRT`](https://github.com/alexsys87/Antminer_S9_OpenWRT).
Сохранён порядок записи (разделы NAND по имени, затем UBI для корневой файловой системы) и
добавлены защиты:

- проверка источника загрузки (не из NAND) и разделов `/proc/mtd`;
- проверка сигнатур и размеров файлов;
- `--dry-run` с меткой на 10 минут: запись без свежего пробного запуска
  запрещена;
- подтверждение словом `INSTALL`;
- `flock` от параллельного запуска;
- журнал в `/tmp/nand_install.log`;
- два этапа: сначала система, потом загрузчик;
- проверка чтением: `mtd verify` сверяет раздел с файлом, а код возврата
  инструмент не выставляет — скрипт читает строку `Success` сам и
  останавливается при `Failed`;
- вторая копия U-Boot пишется `mtd -p <смещение> write` и проверяется
  `nanddump` и `cmp`;
- корневая файловая система копируется из `/rom` (read-only squashfs), а не из работающей
  системы;
- две команды в LuCI через `luci-app-commands` (раздел «Система → Команды»):
  пробный запуск и установка; установка работает только со свежей меткой
  пробного запуска.

## 5. Специфика под PCM5102 (вне этого репозитория)

Битстрим в `bitstream/` — штатный, из релиза автора. Своя сборка делается
локально в Vivado внешним скриптом, которого в репозитории нет:

- выход I2S для PCM5102 — на колодку **J6** (U14/U15/U18);
- RF-антенна приёмника — на **J8** (V16/W16);
- выход FM-передатчика — на **J8** (Y18).

## 6. Что не меняется

- `README.md`, `README_ru.md` — текст автора; `README_ru.md` переименован
  из `README.ru.md`, ссылка в `README.md` исправлена;
- `vivado_2023.2/` — проект не правится на месте;
- `packages/` — только девять файлов из раздела 2.

## 7. Как посмотреть различия

<!-- refscheck: allow -->
```bash
git log --oneline upstream/main..main      # коммиты поверх автора
git diff upstream/main --stat              # затронутые файлы
git diff upstream/main                     # полный дифф
```
