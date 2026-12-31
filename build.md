# Сборка образа OpenWrt для Antminer S9

Форк репозитория `alexsys87/sdr_fm_receiver_zynq_7010`: пакеты автора + слой сборки
свежего OpenWrt. Что именно изменено относительно оригинала — в [`fork_changes.md`](fork_changes.md).

**Что взято у автора без изменений:** проект Vivado (`vivado_2023.2/`), 19 пакетов
автора из `packages/` (изменены девять файлов по версии upstream — см. `fork_changes.md`),
README. Загрузчик — собственная сборка U-Boot 2026.10 в `bootloader/mainline/`
(вариант по умолчанию); пара автора в `bootloader/author/` остаётся для восстановления.
Битстрим — из релиза автора. `nand_install` — идея автора
(его второй проект `Antminer_S9_OpenWRT`), наш пакет её развивает.

Справочные материалы по плате и дизайну — в [`docs/`](docs/README.md): аудиопотоки,
распиновка колодок, пересборка битстрима (на английском и русском).

## Что получается на выходе

`openwrt-zynq-generic-bitmain_zynq-antminer-s9-squashfs-sdcard-<вариант>-<хеш>.img.gz` —
образ для SD-карты. Имя формирует OpenWrt; конвейер добавляет вариант загрузчика
и семь знаков коммита, чтобы файл сопоставлялся с прогоном.

| Раздел | Содержимое |
|---|---|
| FAT, 16 Мб, метка `ANTMINER_S9` | `boot.bin`, `u-boot.img`, `uboot.bin`, `uboot_env.bin`, `uboot_env_nand.bin`, `uEnv.txt`, `system.bit.gz`, `fit.itb` |
| squashfs + overlay | корневая система OpenWrt с пакетами автора |

## Запись на карту

Прошивка платы не требует JTAG: образ пишется на microSD, плата загружается с неё.

**Linux:**

```bash
lsblk                                   # найти карту, проверить /dev/sdX
gunzip -c openwrt-zynq-generic-bitmain_zynq-antminer-s9-squashfs-sdcard-<вариант>-<хеш>.img.gz | sudo dd of=/dev/sdX bs=4M conv=fsync status=progress
sync
```

`dd` не распаковывает: `gunzip -c` распаковывает образ на лету в канал. Если сначала
записать на карту сам `.gz`, карта не загрузится. Отдельный файл — `gunzip -k openwrt-zynq-generic-bitmain_zynq-antminer-s9-squashfs-sdcard-<вариант>-<хеш>.img.gz`.

**Windows — Rufus** (<https://rufus.ie>, переносная версия):

1. Вставить карту, в поле **Устройство** выбрать её.
2. **ВЫБРАТЬ** → `openwrt-zynq-generic-bitmain_zynq-antminer-s9-squashfs-sdcard-<хеш>.img.gz` (Rufus распаковывает `.gz` сам).
3. Схема раздела — `MBR`, целевая система — `BIOS (или UEFI-CSM)`.
4. **СТАРТ** → подтвердить → дождаться **ГОТОВО**.

**Windows — Win32 Disk Imager** (<https://sourceforge.net/projects/win32diskimager/>):

1. Распаковать образ (`7-Zip` или `gzip -d`): программа не читает `.gz` и `.xz`.
2. **Image File** — распакованный `.img`; **Device** — буква карты.
3. **Write** → подтвердить → **Done**.

После записи Windows может предложить отформатировать карту — откажитесь: это
FAT-раздел с загрузчиком. Запись стирает всё содержимое карты.

**Перед включением проверьте перемычки.** Режим загрузки задают JP1–JP4: `0` — шунт
на контактах 1–2, `1` — на контактах 2–3. Для SD-карты нужны **две перемычки
в положении 1: JP2 и JP4**; JP1 и JP3 остаются в 0.

```
        JP1  JP2  JP3  JP4
SD       0    1    0    1
NAND     0    1    0    0
JTAG     0    0    0    0
```

JP1 — PLL bypass, во всех режимах загрузки 0. Значение `0 0 0 0` — это Cascade JTAG,
с ним плата с карты не загрузится. Полная таблица режимов — даташит платы, лист 1.

## Первичная настройка после первой загрузки

Образ настраивает себя сам: `/etc/uci-defaults/99_antminer_setup` выполняется
один раз и удаляется. Что получается:

| Что | Значение |
|---|---|
| Сеть | единственный интерфейс `eth0` по DHCP; `packet_steering = 1` |
| IPv6 | выключен полностью, служба `odhcpd` отключена |
| Время | `Europe/Moscow`, `MSK-3`, NTP-серверы заданы явно |
| MAC | `02:…`, генерируется при первой загрузке, хранится в `/etc/antminer-mac` |
| Hostname | `owrt-zynq7010-XXXX` (последние 4 знака MAC) |

Правки вносятся в `files/etc/uci-defaults/99_antminer_setup` только до сборки:
на уже прошитой плате файл удалён, нужна перепрошивка.

### Окружение U-Boot

`/etc/fw_env.config` указывает, где `fw_printenv` ищет окружение: раздел NAND
`uboot_env` (`/dev/mtd3`) двумя копиями по 128 Кб — смещения `0x0` и `0x20000`.
Без файла пакет `uboot-envtools` при каждой загрузке печатает две ошибки — `fw_loadenv`
вызывает `fw_printenv` в preinit. Проверка на плате:

```sh
cat /proc/mtd          # boot, uboot, fpga, uboot_env, kernel, rootfs
fw_printenv            # без ошибок; до записи NAND значение может быть пустым
```

## Требования

- Linux или WSL2 (сборка OpenWrt на Windows не поддерживается).
- ~40 Гб свободного места, 4+ Гб RAM.
- Пакеты сборки: `build-essential clang flex bison g++ gawk gcc-multilib g++-multilib
  gettext git libncurses-dev libssl-dev python3 python3-setuptools rsync unzip
  zlib1g-dev file libelf-dev wget ca-certificates ccache`.

## Локальная сборка

<!-- refscheck: allow -->
```bash
# 1. дерево OpenWrt нужной версии
git clone --depth 1 -b "$(cat .openwrt-version)" https://github.com/openwrt/openwrt.git openwrt

# 2. патчи, фиды, конфигурация
bash scripts/apply.sh ./openwrt

# 3. сборка
cd openwrt
make -j"$(nproc)" download
make -j"$(nproc)" -k world

# 4. проверки (из корня репозитория)
sha256sum -c scripts/expected_artifacts.sha256      # входные двоичные файлы
bash scripts/check_packages.sh ./openwrt            # имена пакетов есть в фидах
bash scripts/check_config.sh ./openwrt              # defconfig ничего не исключил
bash scripts/verify_image.sh ./openwrt/bin/targets/zynq/generic   # образ работоспособен
```

Результат: `openwrt/bin/targets/zynq/generic/*.img.gz`.

## Сборка в GitHub Actions

Workflow `.github/workflows/010_build.yml` запускается:

- вручную (`workflow_dispatch`, можно указать тег OpenWrt, пакет и параллельность);
- при изменениях входов сборки: `packages/`, `target_patches/`, `configs/`, `files/`,
  `bootloader/`, `bitstream/`, `scripts/`, `.openwrt-version`, `release_notes.json`,
  `.github/workflows/010_build.yml`. Заметки `CHANGELOG.md` в фильтр не входят:
  их правка сборку не запускает (BL-033).

Образ и итоговый `.config` выкладываются артефактом `sdcard-<вариант>-<тег>-<хеш>`;
имя файла внутри тоже содержит вариант и хеш коммита (шаг `2.17 Tag image with commit`).
`build.log`, `retry.log`, `.config`, `build-info.txt`, `patch-status.txt` и `openwrt/logs/`
выкладываются артефактом `build-logs-<вариант>-<run_id>-<хеш>` — **всегда**, не только при падении:
без успешного лога не с чем сравнивать.

Сборка идёт как `make -k world`: при ошибке она не останавливается на первом
пакете, а доводит проход и печатает **все** сломанные пакеты. Это экономит
полный прогон (~1,5 ч) на каждый следующий дефект.

`.github/workflows/272_watch_upstream.yml` раз в сутки (06:00 UTC) проверяет новые стабильные релизы
OpenWrt (`scripts/watch_upstream.js`, файлы `watch_*.txt` — имена из `configs/project.env`):
если тег новее, чем в `.openwrt-version`, открывает Issue `[update] [upstream]: openwrt <версия>`
и проверяет, что весь стек патчей ложится на новый тег (клон тега + `git apply --check`
каждого патча по порядку). Если стек ложится, репозиторий публичный и Issue открыт
этим прогоном, шаг 2.2 запускает `010 build` с тегом (`openwrt_tag`), шаг 2.3 после
успешной сборки закрепляет `.openwrt-version` коммитом и закрывает Issue с итогом;
на падении шаг 2.4 оставляет Issue открытым с комментарием, версия не меняется.
Если стек не ложится, сборка не запускается, Issue остаётся открытым для ручной
правки патчей. Повторная сверка второй сборки не запускает (одна попытка на
обновление).

`.github/workflows/270_cleanup_runs.yml` (копия шаблона Канона, собирается
`workflow_render.js`) раз в сутки запускает чистку истории Actions через `cleanup.js`
Канона: успешные и упавшие прогоны хранятся 14 дней, отменённые и пропущенные — 5
(RT-004, T04–T06). Сохраняются всегда прогоны по тегам, текущий прогон,
по одному последнему прогону каждого итога на workflow и прогоны, названные строкой
`Source-Run: <номер>` в теле релиза. Параметры (`workflow`,
`success_days`, `failed_days`, `noise_days`, `dry_run`) задаются при ручном запуске;
`workflow: all` чистит все workflow репозитория. GitHub считает workflow по пути
файла, поэтому прогоны прежних имён под фильтр по текущему файлу не попадают;
разово их можно удалить с `workflow: all`.

`.github/workflows/273_cleanup_artifacts.yml` (копия шаблона Канона) раз в сутки
чистит артефакты прогонов и версии Компонентов через `cleanup.js`: ассеты релизов
и защищённые прогоны сохраняются, окно повторной проверки — 14 дней
(`window_days`), число последних версий Компонента на вид — 2 (`keep_versions`).

`.github/workflows/010_build.yml` — единый конвейер из четырёх пронумерованных шагов:
`01 lint` → `02 build` → `03 qemu smoke` → `04 release`. Каждый шаг назван номером,
номер стоит и в `name:` и виден в списке прогона: сбой называет свой шаг.
Шаги связаны зависимостями: `02 build` стартует только после успешного `01 lint`
(минута линта не пускает 90-минутную сборку с битым входом), `03 qemu smoke` —
после сборки, `04 release` — последним. По тегу `v*` шаги 02–03 пропущены, поэтому
релиз запускается по `!cancelled()`, а не по успеху соседей: публикация берёт готовый
образ из успешного прогона шагов 01–03, пересборки нет.

`.github/workflows/050_auto_tag.yml` публикует без отдельного диалога: после
успешной сборки на `main` он читает версию из `CHANGELOG.md`, создаёт тег через API
и запускает шаг `04 release` того же конвейера. Если тег уже существует, шаг
завершается без публикации. Ручной запуск — `gh workflow run 050_auto_tag.yml`
(можно указать `run_id`).

### Проверка в QEMU

QEMU — шаг `03 qemu smoke` конвейера: идёт после сборки, берёт её артефакт,
пересборки нет. Перепроверить образ можно, повторив только этот шаг —
прогон сохраняет свои артефакты, повтор их не пересобирает:

```bash
# повторить шаги прогона, завершившиеся ошибкой (обычно это 03 qemu smoke)
gh run rerun <run_id>

# один конкретный шаг: JOB_ID берётся из `gh run view <run_id> --json jobs`
gh run rerun <run_id> --job <job_id>
```

Что делает `scripts/qemu_smoke.sh`: распаковывает образ, дополняет его до 256 Мб
(модель SD в QEMU принимает только размер-степень-двойки), достаёт `fit.itb` из FAT,
вынимает ядро и DTB через `dumpimage`, заворачивает ядро в uImage с адресами `0x8000`
(иначе QEMU грузит голый Image по `0x10000`, а ядро слинковано на `0x8000`), грузит с
DTB и образом в роли SD-карты и ждёт на `ttyPS0` (= второй UART QEMU, `0xE0001000`).
PASS — консоль дошла до init (`procd: - init complete -`) или до приглашения
getty, а `uci-defaults` применились; FAIL — kernel panic или тишина.
В QEMU нет подтяжек MIO: кнопки с активным низким уровнем читаются нажатыми,
и preinit входит в failsafe по событию кнопки. Шаг снимает этот флаг у кнопок
в своей копии дерева устройства; остальное дерево не меняется.

**Ограничение:** PL (радио, I2S, антенны) QEMU не эмулирует — проверяется базовая
система (ядро, DTB, squashfs-корень, procd), а не звук. Кнопки, распиновка и уровни
сигналов проверяются только на реальной плате.

### Релиз

Публикация происходит без отдельного диалога: успешная сборка на `main` передаёт
управление workflow `050_auto_tag.yml`. Он читает версию из верхнего раздела
`CHANGELOG.md`, проверяет, что тега ещё нет, создаёт тег на проверенном коммите
и запускает `04 release`. Шаг `04 release` ничего не собирает: берёт артефакт
`sdcard-*` из успешного прогона шагов `01–03` того же коммита, считает SHA-256
и прикладывает файл к релизу. Текст заметок берётся из раздела версии
в `CHANGELOG.md` (RN-001–RN-005); языки и происхождение задаёт `release_notes.json`,
машинные строки `Source-Run` и сокращённого коммита подставляет конвейер;
таблица ассетов и маркер не используются.

Повторная публикация по тегу не пересобирает образ: тег запускает только
`01 lint` и `04 release`. Ручные команды остаются для повторного выпуска:

```bash
# по тегу (запускается автоматически)
git tag vX.Y.Z && git push origin vX.Y.Z

# вручную: тег и/или конкретный прогон
gh workflow run 010_build.yml -f tag=vX.Y.Z
gh workflow run 010_build.yml -f release_run_id=<run_id>

# обновить уже существующий релиз
gh workflow run 010_build.yml -f tag=vX.Y.Z -f overwrite=true
```

**Нумерация релизов.** Тег — версия **образа этого проекта**, а не версия OpenWrt.
Тег `v1.0.0` занят релизом автора прошивки, поэтому первый выпуск проекта —
`v1.0.1`, следующие — `vX.Y.Z`. Версия OpenWrt, на которой собран образ, указана
в разделе «База сборки» заметок; проект базы — `release_notes.json` → `buildBase`.
Имя файла образа задаёт OpenWrt; версии OpenWrt в нём нет, зато конвейер добавляет
семь знаков коммита
(`openwrt-zynq-generic-bitmain_zynq-antminer-s9-squashfs-sdcard-<хеш>.img.gz`).

Правила, которые workflow проверяет сам:

- тег обязан начинаться с `v`;
- для коммита тега должен быть **успешный** прогон с артефактом `sdcard-*` (иначе релиз
  не создаётся; прогон по тегу образа не собирает и сам в кандидаты не попадает);
- при явном `release_run_id` проверяется, что прогон успешен;
- существующий релиз не перезаписывается без `overwrite=true`;
- тег с дефисом (`v1.1.0-rc1`) помечается как pre-release.

Заметки собираются из раздела версии `CHANGELOG.md`; таблица артефактов и строка
`Source-Run` подставляются конвейером. Списка коммитов в заметках нет (RN-005):
для полной истории даётся ссылка на сравнение версий.

**Важно:** артефакт образа хранится в Actions 14 дней, диагностические отчёты
(логи сборки, QEMU, shellcheck) — 7 дней (RT-004); постоянная копия результата —
файл, приложенный к релизу.

### Что проверяется до и после сборки

| Проверка | Где | Что ловит |
|---|---|---|
| `shellcheck`, `actionlint` | шаг `lint` | ошибки в скриптах и YAML workflow |
| `scripts/expected_artifacts.sha256` + магия битстрима | шаг «Verify input artifacts» | битый коммит, порча переводов строк, подмена двоичного файла |
| `scripts/check_patch_layer.sh` + `configs/patch_layer.txt` | шаг «Audit patch layer» | патч лёг частично или не лёг вовсе |
| `scripts/check_config.sh` | шаг «Verify config» | `defconfig` без сообщения исключил пакет или поменял значение |
| `scripts/check_packages.sh` | шаг «Verify config» | имени пакета нет в индексе фидов (опечатка или переименование) |
| `scripts/verify_image.sh` + `configs/image_expectations.txt` | шаг «Verify image» | образ без битстрима, без kmod, с чужим деревом устройства, без узлов PL в DTB, без `/sbin/nand_install` |
| `scripts/qemu_smoke.sh` | шаг `03 qemu smoke` | ядро не стартует на DTB, корень не монтируется, init не доходит |

Проверки запускаются и локально:

```bash
sha256sum -c scripts/expected_artifacts.sha256
bash scripts/check_config.sh ./openwrt
bash scripts/verify_image.sh ./openwrt/bin/targets/zynq/generic
```

`verify_image.sh` требует `gzip`, `sha256sum`, `sfdisk` и `mtools`; проверки
`squashfs-tools` (`unsquashfs`) и метки тома (`blkid`) выполняются, если инструмент
установлен, иначе печатают `SKIP`.
Отсутствие битстрима считается провалом: такой образ грузится, но PL остаётся
пустым. Осознанно собрать образ без него: `ALLOW_MISSING_BITSTREAM=1`.

## Загрузчик

`boot.bin` и `uboot_env.bin` **не собираются**: пара автора поставляется готовой
в `bootloader/author/`. Вариант `mainline` — собственная сборка U-Boot 2026.10:
`boot.bin` и `u-boot.img` собирает `081_component_uboot.yml`, `uboot.bin` для NAND —
копия `u-boot.img`. Конвейер `010 build` для варианта с `COMPONENT` в
`variant.env` скачивает пару
из релиза Компонента по неизменяемой версии: SHA-256 архива задан в
`configs/uboot_component.env`, контрольная сумма и размер сверяются до распаковки,
`component-ref.txt` вкладывается в артефакт образа; локально ту же пару скачивает
`scripts/fetch_uboot_component.sh mainline`. Вариант выбирается переменной
`BOOTLOADER`; вариант по умолчанию — `BOOTLOADER_DEFAULT` в `configs/project.env`
(`mainline`). U-Boot из OpenWrt 25.12
(версия 2019.07) для этой платы не собирается — поддержка в upstream написана
под U-Boot 2026.04, а FSBL для платы строится в Vitis, а не в OpenWrt.

Поэтому пакет `uboot-zynq` в бэкпорте намеренно исключён. Подробности и
контрольные суммы — [`bootloader/README.md`](bootloader/README.md).

## Битстрим

`bitstream/system.bit.gz` собирается **локально** в Vivado — в CI это невозможно
(лицензия node-locked). Подробности — [`bitstream/README.md`](bitstream/README.md).

Без файла образ соберётся, но PL останется пустым: радио и звук работать не будут.

## Модули ядра и официальные репозитории

**Модули ядра из официального репозитория в этот образ не установятся.** Это не
поломка сборки, а свойство системы пакетов OpenWrt.

Каждый kmod объявляет точную зависимость от пакета `kernel`:

```
EXTRA_DEPENDS := kernel (=$(LINUX_VERSION)~$(LINUX_VERMAGIC)-r$(LINUX_RELEASE))
```

`LINUX_VERMAGIC` вычисляется из конфигурации ядра. Официальные модули собраны с
вермагией `6.12.112-1-ae24847679775ceb14a3d3c24ef38548` — это видно по имени
каталога на `downloads.openwrt.org`. Наша конфигурация отличается: добавлено
устройство и включены свои kmod-пакеты, поэтому вермагия другая, а значит и версия
пакета `kernel` другая.

| Что ставится | Результат |
|---|---|
| kmod из официального репозитория | отказ: невыполнимая зависимость `kernel (=...)` |
| обычный пакет (пользовательский) без kmod-зависимостей | обычно ставится: архитектура `arm_cortex-a9_neon` и musl совпадают |
| пакет, тянущий kmod | отказ по той же причине |

Что делать:

1. **Включать нужные kmod в конфиг сборки** — самый простой путь. Модуль попадёт
   в образ, и ставить его в рантайме не придётся.
2. **Публиковать свой репозиторий kmod.** Сборка создаёт
   `bin/targets/zynq/generic/kmods/<версия-ядра>-<вермагия>/`. Достаточно выложить
   этот каталог и указать адрес в конфигурации пакетного менеджера образа.

Свести вермагию к официальной нельзя: наше устройство само по себе добавляет
символы в конфигурацию ядра.

> В OpenWrt 25.12 пакетный менеджер — **apk** (файлы `.apk`), а не `opkg`.
> Рецепты и команды из старых инструкций (`opkg install`) не применимы.

## Переход на новую версию OpenWrt

Версия задаётся **в одном месте** — файле `.openwrt-version`. Всё остальное
подхватывается автоматически: workflow читает файл, `apply.sh` берёт цель и
подцель из конфига.

| Что | Где | Сейчас | Когда менять |
|---|---|---|---|
| Версия OpenWrt | `.openwrt-version` (имя — `OPENWRT_VERSION_FILE`) | значение файла | при выходе релиза; watcher делает это сам |
| Репозиторий OpenWrt | `configs/project.env` → `OPENWRT_REPO_URL` | `https://github.com/openwrt/openwrt.git` | при переходе на форк или зеркало |
| Каталог сборки | `configs/project.env` → `OPENWRT_DIR` | `openwrt` | почти никогда |
| Цель / подцель | `configs/zynq_antminer_s9.config` → `CONFIG_TARGET_*`; скрипты читают их из `BUILD_CONFIG` | `zynq` / `generic` | при смене платформы |
| Префикс артефакта | `configs/project.env` → `ARTIFACT_PREFIX` | `sdcard` | косметика |
| Таймаут сборки | `010_build.yml` → `timeout-minutes` | `330` | если сборка стала дольше |
| Параллельность make | `configs/project.env` → `DEFAULT_JOBS` | `4` (не больше `nproc`) | при OOM — снижать; при большом раннере — поднимать |
| Репозиторий для слежения | `configs/project.env` → `OPENWRT_REPO_URL`, `OPENWRT_UPSTREAM_SLUG`, `OPENWRT_UPSTREAM_NAME`; читает `scripts/watch_upstream.js` | `openwrt/openwrt` | при переходе на форк |
| Файл версии | `configs/project.env` → `OPENWRT_VERSION_FILE` | `.openwrt-version` | почти никогда |
| Раскладка дерева OpenWrt | `configs/project.env` → `OPENWRT_TARGET_LINUX_DIR`, `OPENWRT_BIN_TARGETS_DIR`, `OPENWRT_BUILD_DIR`, `OPENWRT_PACKAGE_INDEX`, `OPENWRT_FEEDS_CONF`, `OPENWRT_FEEDS_SCRIPT`, `OPENWRT_HOST_BIN_DIR`, `OPENWRT_CONFIG_FILE`, `OPENWRT_LOGS_DIR`, `KERNEL_FINAL_CONFIG_GLOB` | `target/linux`, `bin/targets`, … | при изменении раскладки исходного репозитория |
| Конфликты с исходным репозиторием | `configs/upstream_fixes.txt` → `UPSTREAM_FIXES_CONFIG` (шаг `3c` `apply.sh`) | `replace_line` для `mpd.init` | при смене версии фида или нового конфликта |
| Ожидания образа | `configs/image_expectations.txt` (секции `[fat_extra]`, `[fit_contains]`, `[dtb_*]`, `[uenv_contains]`, `[uenv_forbidden]`, `[rootfs_*]`, `[qemu_*]`) | состав образа | при смене состава образа |
| Идентичность git | `configs/project.env` → `GIT_USER_NAME`, `GIT_USER_EMAIL` | `zevs44`, noreply | при смене владельца |
| Контракт Компонента | `configs/project.env` → `COMPONENT_REF_FIELDS`, `UBOOT_COMPONENT_ARCHIVE_FILES`, `UBOOT_SD_FILES`, `UBOOT_NAND_FILES`; `configs/uboot_component.env` → `COMPONENT` | см. файлы | при смене контракта Компонента |
| Вариант загрузчика по умолчанию | `configs/project.env` → `BOOTLOADER_DEFAULT` и переменная репозитория `DEFAULT_BOOTLOADER` (шаг `1.2` сверяет значения) | `mainline` | при смене варианта по умолчанию |
| Библиотека повтора сети | `scripts/lib/retry.sh`; подключается в шагах как `. scripts/lib/retry.sh` | `scripts/lib/retry.sh` | при смене библиотеки |
| Файлы сверки версий | `configs/project.env` → `WATCH_VERSIONS_FILE`, `WATCH_UPDATES_FILE`, `WATCH_PATCHES_FILE`, `WATCH_REPORT_FILE` | `watch_versions.txt`, `watch_updates.txt`, `watch_patches.txt`, `watch_report.md` | почти никогда |
| Фильтр стабильных тегов | `scripts/watch_upstream.js` (`STABLE_TAG`) | `^v[0-9]+\.[0-9]+\.[0-9]+$` | если нужны rc-сборки |
| Цель и устройство | `configs/zynq_antminer_s9.config` | `CONFIG_TARGET_zynq*`, `..._DEVICE_bitmain_zynq-antminer-s9` | при смене платы |

Порядок перехода:

1. Изменить `.openwrt-version` (или дождаться watcher'а — он сам проверит, что патчи ложатся,
   и не закрепит версию, если нет).
2. Запустить сборку вручную: `gh workflow run 010_build.yml`.
3. Если патч не лёг — пересобрать его на новой базе, см. `target_patches/README.md`.
4. Записать изменение в `fork_changes.md`.

> **Когда бэкпорт `0001` станет лишним.** Поддержка платы уже есть в upstream master
> и появится в стабильной ветке после 25.12 — вероятно, в 26.x.
> Как только `target/linux/zynq/image/Makefile` в новой базе уже содержит
> `Device/bitmain_zynq-antminer-s9`, патч `0001` перестаёт ложиться: `apply.sh` упадёт
> с `патч не ложится`. Тогда `0001` удаляется (или из него остаются только DTS-патчи,
> которых нет в upstream), а `0200` пересобирается на новой базе. Шаг «Audit patch layer»
> в `010_build.yml` тоже проверяет файлы, которые создаёт `0001`, — его список нужно
> обновить вместе с патчем.

## Если сборка завершилась с ошибкой

| Симптом | Причина | Что делать |
|---|---|---|
| `патч не ложится на это дерево` | сменилась версия OpenWrt | пересобрать патч на новой базе, см. `target_patches/README.md` |
| `No rule to make target .../system.bit.gz` | патч `0200` не применился | проверить порядок патчей в `target_patches/` |
| пакет автора не собирается | дрейф API ядра или LuCI | править пакет, запись в `fork_changes.md` |
| `No space left on device` | мало места | освободить диск, `make clean` |
| образ есть, но плата не грузится | нет `boot.bin`/`uEnv.txt` в FAT | проверить, что `apply.sh` отработал без ошибок |
| `Verify config` завершился с ошибкой на `CONFIG_PACKAGE_*` | `defconfig` исключил пакет: нет в фидах или не разрешилась зависимость | смотреть шаг «Verify config», чинить зависимость пакета |
| `Verify image` завершился с ошибкой | собрался, но образ неработоспособен | таблица `PASS/FAIL` в шаге; битстрим, kmod, дерево устройства |
| сборка завершилась с ошибкой, но имени пакета нет | падение на установке пакетов или сборке образа | шаг `Build` печатает последние строки `build.log`; целиком — в артефакте `build-logs-<run_id>-<хеш>` |

Логи сборки: `openwrt/logs/`; в CI они выкладываются артефактом
`build-logs-<run_id>-<хеш>`
вместе с `build.log`, `.config`, `build-info.txt` и `patch-status.txt`.
