# Своя сборка U-Boot: варианты, решение и устройство

> Дата последнего обновления: 20.12.2026.

> Инженерная заметка о загрузчике: почему выбрана собственная сборка U-Boot
> из mainline, что она даёт и как устроены сборка компонента и выбор пары.
> Решение принято 04.12.2026 (вариант B); пара `mainline` собрана и принята
> на плате 05.12.2026 (загрузка с SD-карты и из NAND), вариант по умолчанию —
> `mainline`; пара автора в `bootloader/author/` остаётся для восстановления.

**Содержание**

- [1. Исходное положение](#1-исходное-положение)
- [2. Варианты](#2-варианты)
- [3. Что даёт atlantian](#3-что-даёт-atlantian)
- [4. Отдельный конвейер компонента](#4-отдельный-конвейер-компонента)
- [5. Совместимость с образом](#5-совместимость-с-образом)
- [6. Риски](#6-риски)
- [7. Устройство решения](#7-устройство-решения)
  - [7.1. Папки и файлы](#71-папки-и-файлы)
  - [7.2. Сборка U-Boot](#72-сборка-u-boot)
  - [7.3. Образ и релиз](#73-образ-и-релиз)
  - [7.4. NAND](#74-nand)
  - [7.5. Приёмка и порядок](#75-приёмка-и-порядок)
  - [7.6. Что нужно обновить](#76-что-нужно-обновить)
  - [7.7. Уточнения 04.12.2026](#77-уточнения-04122026)
- [8. Источники](#8-источники)
- [Граница проверки](#граница-проверки)

## 1. Исходное положение

Пара автора: `bootloader/author/boot.bin` — U-Boot SPL 2016.03 из релиза автора,
`bootloader/author/u-boot.img` — U-Boot 2025.01-OpenWrt. Пара проверена на плате:
SPL грузит `u-boot.img`, тот читает `uEnv.txt` с FAT и загружает `fit.itb`.
NAND-загрузчик — отдельный `uboot.bin` 2016.03 с окружением в `uboot_env`.

Недостатки: зависимость от готового бинарника, старая версия, нет воспроизводимой
сборки. Преимущество: проверено, ничего не ломается.

## 2. Варианты

| Вариант | Что делается | Плюсы | Минусы |
|---|---|---|---|
| A. Оставить готовый | Ничего не менять | Нулевой риск, проверено | Зависимость от релиза автора, старая версия |
| B. Свой SPL из mainline U-Boot | Собрать по образцу atlantian: закреплённый U-Boot, defconfig `bitmain_antminer_s9`, скрипты сборки | Воспроизводимость, свежий U-Boot, без Vivado | Нужно проверить загрузку и NAND; пара SPL и `u-boot.img` должна быть одной сборки |
| C. FSBL из Vitis/SDK | XSA, шаблон FSBL, bootgen, `u-boot.elf` | Штатный путь Xilinx | Нужны Vivado/Vitis и корректный XSA; FSBL грузит `u-boot.elf`, а не `u-boot.img`; больше работы |

Выбран вариант **B** (04.12.2026).

## 3. Что даёт atlantian

Репозиторий `BlackF1re/atlantian` (GPL-2.0) уже собирает SPL из mainline
U-Boot без Vivado:

- `config/u-boot.env` <!-- pathcheck: allow -->: U-Boot **2026.10**, коммит `5508406…`,
  defconfig `bitmain_antminer_s9_defconfig`;
- `scripts/prepare-uboot-source.sh` <!-- pathcheck: allow --> — клон по закреплённому коммиту;
- `scripts/patch-uboot-nand.sh` <!-- pathcheck: allow --> — патчи NAND, режим `--spl-loader`;
- `scripts/build-uboot.sh` <!-- pathcheck: allow --> — `spl/boot.bin` <!-- pathcheck: allow --> и `u-boot.img`, проверки конфига,
  `sha256sums`;
- `scripts/build-uboot-nand.sh` <!-- pathcheck: allow --> — NAND-вариант `uboot.bin` с FIT;
- `board/uboot_bitmain-antminer-s9.dts`, `config/nand-layout.env` <!-- pathcheck: allow -->.

Их `BOOTCOMMAND`:

```text
fatload mmc 0:1 0x03000000 boot.scr && source 0x03000000
```

Для нашей схемы нужен либо `boot.scr`, который грузит наш `fit.itb`, либо
пересборка с нашим `BOOTCOMMAND` (`uEnv.txt` и `fit.itb`).

## 4. Отдельный конвейер компонента

Сборка U-Boot вынесена в конвейер `081_component_uboot.yml` (запуск вручную):

1. checkout скриптов atlantian (или их копии в `uboot_src/`) и U-Boot по коммиту;
2. `prepare-uboot-source.sh`, `patch-uboot-nand.sh`, `build-uboot.sh`;
3. проверка `boot.bin`, `u-boot.img`, контрактов конфига;
4. приложение `sha256sums`, `uboot.commit`, `uboot.version`;
5. публикация релиза Компонента `uboot-mainline-<коммит>` (постоянная копия) и артефакта;

Сборка U-Boot не входит в каждый прогон образа: только по запросу или при
смене закреплённой версии. Постоянная копия пары — релиз `uboot-mainline-<коммит>`.

## 5. Совместимость с образом

- **SPL и `u-boot.img` — одна пара.** Нельзя смешивать новый SPL со старым
  `u-boot.img`.
- **Команда загрузки.** Наш образ использует `uEnv.txt` и `fit.itb`;
  atlantian — `boot.scr`. Нужен переходный `boot.scr` или свой `BOOTCOMMAND`.
- **NAND.** У atlantian 16 Мб raw boot и 240 Мб UBI; у нас kernel 10 Мб и
  rootfs 238,5 Мб. NAND-вариант — отдельный инкремент с их `nand-layout.env`.
- **ОЗУ.** Atlantian поддерживает 512 Мбит и 1 Гбит; наша плата — 1 Гбит.
- **Лицензия.** Atlantian — GPL-2.0: при переносе скриптов нужны уведомление,
  текст лицензии и исходники. Это не отменяет риска лицензии автора прошивки.

## 6. Риски

- Неверная сборка SPL — плата не стартует; нужен запасной `boot.bin` на карте
  и путь восстановления.
- `ps7_init` для Vitis-варианта: неверные DDR/клоки/MIO — зависание до консоли.
- NAND-драйвер и `bootcmd` в собственном U-Boot могут отличаться от авторских.
- Артефакты Actions истекают; постоянная копия — только релиз.
- «Свежий» U-Boot без закреплённого коммита ломает воспроизводимость.
- Смена U-Boot — отдельный инкремент с проверкой SD и NAND на плате.

## 7. Устройство решения

### 7.1. Папки и файлы

```text
uboot_src/                    рецепт сборки, в образ не входит
  config/uboot.env            версия, коммит, репозиторий, defconfig
  config/nand-layout.env      смещения разделов NAND
  patches/                    патчи zynq_nand.c и Kconfig (GPL-2.0, atlantian)
  scripts/                    build-sd.sh, build-nand.sh и подготовка исходников
bootloader/
  README.md                   правило выбора и порядок обновления пары
  author/                     пара автора
    variant.env  sha256sums  boot.bin  u-boot.img  uboot.bin  uboot_env*.bin
  mainline/                   наша пара из 081 component uboot
    variant.env  sha256sums  boot.bin  u-boot.img  uboot.bin
    uboot.commit  uboot.version
```

`variant.env` описывает имя, источник, состав `FILES` и допустимость NAND
(`NAND_INSTALL=yes|no`). `scripts/apply.sh` получает `BOOTLOADER=author|mainline`,
читает манифест, сверяет `sha256sums`, копирует файлы в `$OWRT/antminer/`
и завершается ошибкой, если обязательного файла нет. Переключение: вход
workflow, переменная репозитория `DEFAULT_BOOTLOADER` или переменная окружения
при локальном запуске.

### 7.2. Сборка U-Boot

1. toolchain `gcc-arm-linux-gnueabihf`, `bison`, `flex`, `libssl-dev`;
2. клон `u-boot` по закреплённому коммиту (`--depth 1`), проверка `HEAD`;
3. `bitmain_antminer_s9_defconfig` (есть в upstream v2026.10 вместе с DTS);
4. патчи NAND: read-only проба для SD, `--spl-loader` для NAND-варианта;
5. `CONFIG_BOOTCOMMAND`: для SD — `load mmc 0 ${loadaddr} uEnv.txt`,
   `env import`, `run uenvcmd`; для NAND — `nandboot` (битстрим из `fpga`,
   `fit.itb` из `kernel`, `bootm`); окружение `ENV_IS_NOWHERE`;
6. статические контракты: размеры SPL и `u-boot.img` под разделы, `bootcmd`
   в `strings u-boot.img`, `.config`, DT `bitmain-antminer-s9`, `sha256sums`;
7. артефакты `uboot-<вариант>-<версия>-<коммит>-sd` и `-nand` (5 дней, RT-010);
   публикация Компонента (шаг 1.10) создаёт релиз `uboot-mainline-<коммит>` с архивом
   пары, `sha256sums`, `uboot.version`, `uboot.commit`, `SIZE.txt` и `component-ref.txt`.

QEMU загрузчик не проверяет: `qemu_smoke.sh` грузит ядро напрямую. Приёмка —
только на плате.

### 7.3. Образ и релиз

`010_build.yml` получает вход `bootloader` (по умолчанию — значение переменной
`DEFAULT_BOOTLOADER`, сейчас `mainline`). Артефакт получает вариант в имени:
`sdcard-<вариант>-<тег>-<sha>`. `run-name` показывает вариант. `04 release` ищет
артефакт своего варианта; `050 auto tag` срабатывает только для варианта по
умолчанию, иначе ручная проверка `mainline` опубликует релиз.

После приёмки на плате пара коммитится в `bootloader/mainline/` (снимок для локальной
сборки), а в `configs/uboot_component.env` вносятся `VERSION` (SHA-256 архива Компонента)
и `SIZE` — по ним `010 build` скачивает пару из релиза `uboot-mainline-<коммит>`.
Релиз Компонента — постоянная копия и источник происхождения (RT-019, RT-020).

Вариант виден явно: имя задания `02 build · <вариант>`, блок «Bootloader» в Summary
с источником и SHA-256, имя файла `…-sdcard-<вариант>-<commit>.img.gz`, подраздел
«Загрузчик» в заметках; `verify_image.sh` сверяет файлы в образе с выбранным
вариантом.

### 7.4. NAND

Своя пара NAND: SPL с драйвером NAND и `uboot.bin` (uImage) с `nandboot`.
Смещения — из `nand-layout.env`: `boot` 0x0 +512 Кб, `uboot` 0x80000 +2560 Кб,
`fpga` 0x300000 +4 Мб, `uboot_env` 0x700000 +512 Кб, `kernel` 0x780000 +10 Мб,
`rootfs` 0x1180000 +238,5 Мб. `nand_install` принимает признак NAND-драйвера
любой из строк (`OnDie ECC` или `Micron on-die ECC`) и проверяет магию uImage;
образ с вариантом без `uboot.bin` завершает NAND-установку ошибкой.
`nand_install` пишет `uboot.bin` дважды: в primary `0x80000` и redundant
`0x1C0000` (слот 1,25 Мб), с проверкой чтением обеих копий.

### 7.5. Приёмка и порядок

1. Собрать пару `081 component uboot`, закоммитить в `bootloader/mainline/`.
2. SD: карта с `bootloader=mainline`, запасная — с `bootloader=author`.
   Проверяются баннер U-Boot 2026.10, `uEnv.txt`, диагностика и `BOOT: PASS`;
   при отказе меняется карта, NAND не тронута.
3. NAND: после `firstboot -y && reboot` на SD-карте — `nand_install --full --yes`
   с карты mainline, загрузка без карты; при отказе — восстановление образом
   с `bootloader=author`.
4. После успешной приёмки SD и NAND — вписать SHA-256 архива и размер из релиза
   `uboot-mainline-<коммит>` в `configs/uboot_component.env` (`VERSION`, `SIZE`) и
   закоммитить пару в `bootloader/mainline/`; вариант по умолчанию — `BOOTLOADER_DEFAULT`
   в `configs/project.env` и переменная репозитория `DEFAULT_BOOTLOADER`; авторская пара
   остаётся доступной для сборки и восстановления.
5. В заметках к релизу — раздел «Загрузчик»: источник пары, версия и коммит.

### 7.6. Что нужно обновить

`bootloader/README.md`, `build.md`, `fork_changes.md`, `configs/uboot_component.env`,
`scripts/expected_artifacts.sha256` и `update_expected_artifacts.sh` (по вариантам).
Слежение за версиями U-Boot ведётся вручную (сверка `watch_upstream.js` отслеживает
только теги OpenWrt); новая версия U-Boot — отдельный коммит `uboot_src/config/uboot.env`
и повторный прогон `081 component uboot`.
Лицензия atlantian GPL-2.0: текст, атрибуция и источник — в `uboot_src/README.md`.

### 7.7. Уточнения 04.12.2026

- Один `boot.bin` с драйверами MMC/FAT и NAND обслуживает SD и NAND; в обоих
  манифестах имя одно.
- Компонент за один прогон собирает обе пары и выкладывает артефакты
  `uboot-mainline-<версия>-<коммит>-sd` и `-nand`.
- `uboot_env*.bin` остаются в `bootloader/author/`; манифест `mainline` ссылается
  на них (данные платы, не версия U-Boot).
- Новая стабильная версия U-Boot: `uboot_src/config/uboot.env` меняется отдельным
  коммитом, прогон компонента и приёмка повторяются; значение по умолчанию и
  `configs/uboot_component.env` автоматически не меняются.

## 8. Источники

- Atlantian: <https://github.com/BlackF1re/atlantian>
- `scripts/build-uboot.sh` <!-- pathcheck: allow -->: <https://github.com/BlackF1re/atlantian/blob/main/scripts/build-uboot.sh>
- `config/u-boot.env` <!-- pathcheck: allow -->: <https://github.com/BlackF1re/atlantian/blob/main/config/u-boot.env>
- U-Boot: <https://github.com/u-boot/u-boot>
- Текущая цепочка загрузки и перемычки — `build.md`, `bootloader/README.md`.

## Граница проверки

Проверено: сборка пары, статические контракты и сверка хешей; загрузка с SD-карты
и из NAND на реальной плате 05.12.2026, установка в NAND с проверкой чтением.
Не проверено: длительная эксплуатация на разных платах и аналоговый тракт звука.
Для результата это означает: пара `mainline` принята на плате и используется
по умолчанию; пара `author` остаётся для восстановления.
