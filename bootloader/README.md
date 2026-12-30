# Загрузчик

В репозитории два варианта загрузчика. **Пара** — согласованный набор файлов
загрузчика: SPL и образ U-Boot, которые загружают друг друга. Файлы из разных
пар не смешиваются: SPL рассчитан на свой образ U-Boot.

`author/` — пара из релиза [автора прошивки](https://github.com/alexsys87)
(`alexsys87`). `mainline/` — наша сборка (репозиторий `zevs44`) из U-Boot 2026.10.
Слово «автор» в этом документе означает автора исходной прошивки, а не авторов
этого репозитория.

Пара `mainline` принята на плате 05.12.2026: загрузка с карты и из NAND,
диагностика `43/0/5` — `RESULT: PASS`. Вариант по умолчанию — `mainline`;
пара автора остаётся для восстановления. Вариант выбирается переменной
`BOOTLOADER` и манифестом `variant.env` в каталоге варианта.

SPL (secondary program loader) — первичный загрузчик, который инициализирует
память и загружает U-Boot. FSBL (first stage boot loader) — начальный загрузчик
Xilinx, который выполняет инициализацию PS.

## Содержание

- [Почему пара автора не собирается здесь](#почему-пара-автора-не-собирается-здесь)
- [Что лежит в author/](#что-лежит-в-author)
- [Что лежит в mainline/](#что-лежит-в-mainline)
- [Как выбирается вариант](#как-выбирается-вариант)
- [Как это попадает в образ](#как-это-попадает-в-образ)
- [Как заменить](#как-заменить)
- [Проверка](#проверка)
- [Граница проверки](#граница-проверки)

## Почему пара автора не собирается здесь

Пакет `uboot-zynq` в OpenWrt 25.12 собирает **U-Boot 2019.07**, а поддержка этой
платы в upstream написана под U-Boot 2026.04 (ветка master). Сборка 2019.07 для
варианта `antminer-s9` не собирается, и починка потребовала бы бэкпорта всего пакета.

Тот же автор в своём репозитории
[alexsys87/Antminer_S9_OpenWRT](https://github.com/alexsys87/Antminer_S9_OpenWRT)
поступает так же: кладёт готовые `boot.bin` и `u-boot.img` в `staging_dir/image`
и копирует их в образ, не собирая загрузчик.

## Что лежит в author/

| Файл | Размер | SHA-256 | Что это |
|---|---|---|---|
| `boot.bin` | 79 263 | `950d19c6e5bfd9d8…` | FSBL: инициализация PS, поиск и загрузка U-Boot |
| `u-boot.img` | 915 008 | `f86c48050993d6af…` | U-Boot 2025.01 для FAT-раздела SD: его грузит SPL с карты |
| `uboot.bin` | 575 828 | `60dd933089a20320…` | U-Boot 2016.03 для раздела NAND `uboot`: его грузит SPL из NAND, с зашитой NAND-загрузкой |
| `uboot_env.bin` | 524 288 | `a5811783049db88f…` | окружение SD-загрузчика (2025.01): одна копия на 512 Кб; лежит в FAT-разделе карты |
| `uboot_env_nand.bin` | 524 288 | `18f49696a66108ab…` | окружение NAND-загрузчика: две копии по 128 Кб с номером копии в байте `flags`; пишется в раздел `uboot_env` |

`uboot_env_nand.bin` собирается из `env_vars.txt` внешним генератором, которого
в репозитории нет. Формат: CRC32, байт `flags` с порядковым
номером копии, данные; две копии по `0x20000`, файл занимает весь раздел 512 Кб.
Файл `uboot_env.bin` остаётся в формате одной копии: его читает SD-загрузчик.

`u-boot.img` и `uboot.bin` — разные сборки U-Boot: первая идёт только на SD-карту,
вторая — только в NAND. `uboot.bin` взят из второго проекта автора
([Antminer_S9_OpenWRT](https://github.com/alexsys87/Antminer_S9_OpenWRT),
`staging_dir/.../image/Antminer_s9-uboot.bin`); его `bootcmd` содержит путь
`nand read` и работает без карты.

Источник — релиз `v1.0.0` (16.08.2026) репозитория
[alexsys87/sdr_fm_receiver_zynq_7010](https://github.com/alexsys87/sdr_fm_receiver_zynq_7010),
FAT-раздел образа `openwrt-zynq-s9-antminer_s9-ext4-sdcard.img.xz`.

`boot.bin` совпадает байт-в-байт с версией из overlay-сборки автора
(`Antminer_S9-boot.bin`), то есть FSBL у обоих его проектов один.

## Что лежит в mainline/

| Файл | Размер | SHA-256 | Что это |
|---|---|---|---|
| `boot.bin` | 121 908 | `8f33f96f5da386c2…` | SPL U-Boot 2026.10: один на SD и NAND, драйверы MMC/FAT и NAND |
| `u-boot.img` | 730 368 | `2f848e839b20806b…` | U-Boot 2026.10 для FAT-раздела SD: читает `uEnv.txt` |
| `uboot.bin` | 730 368 | `2f848e839b20806b…` | тот же образ для раздела NAND `uboot` (копия `u-boot.img`) |
| `uboot.commit` | — | — | закреплённый commit U-Boot: `5508406582f6f7120dce0c4b3059819a41788db2` |
| `uboot.version` | — | — | версия: `2026.10` |

Один SPL обслуживает обе загрузки: в нём собраны драйверы MMC/FAT и NAND.
`u-boot.img` содержит `bootcmd`, который сначала читает `uEnv.txt` с карты,
а при её отсутствии загружает битстрим из раздела `fpga` и `fit.itb` из `kernel`.
Для NAND используется та же сборка, скопированная как `uboot.bin`; `nand_install`
проверяет в SPL строку `Micron on-die ECC`.

Общие `uboot_env.bin` и `uboot_env_nand.bin` берутся из `author/` (поле
`ENV_FILES` в `variant.env`): это данные платы, а не версия U-Boot. Пара
`mainline` собрана с `CONFIG_ENV_IS_NOWHERE`: среду она не хранит, загрузка
идёт по встроенным значениям и `uEnv.txt` с карты, а `uboot_env` пишется
для совместимости с парой автора при восстановлении.

Рецепт сборки — `uboot_src/` (GPL-2.0, атрибуция atlantian в его `README.md`).
Пара пересобирается workflow `081 component uboot`; постоянная копия — релиз
`uboot-mainline-<коммит>` (ассет-архив и `component-ref.txt`).

Конвейер `010 build` для варианта с `COMPONENT` в `variant.env` (`mainline`) скачивает пару из релиза Компонента:
версия задаётся SHA-256 архива в `configs/uboot_component.env`, контрольная сумма
и размер сверяются до распаковки, а `component-ref.txt` вкладывается в артефакт
образа `sdcard-…`. Файлы в `mainline/` — снимок принятой пары 05.12.2026 для
локальной сборки; CI собирает образ из пары выбранной версии релиза.

Источник пары — артефакты прогона `081 component uboot` `47533699893` (`#68`),
собранные из `uboot_src/config/uboot.env` (commit `5508406…`) скриптом
`uboot_src/scripts/build_uboot.sh`; контрольные суммы — `sha256sums`.
Прежняя пара (`47334304735`, `#4`) заменена пересборкой без префикса
`AtlANTian` в сообщениях SPL.

## Как выбирается вариант

- Вручную в конвейере: вход `bootloader=author|mainline`.
- Для push-сборок: `BOOTLOADER_DEFAULT` в `configs/project.env` (сейчас `mainline`);
  переменная репозитория `DEFAULT_BOOTLOADER` используется 050 и именем прогона.
- Локально: `BOOTLOADER_DEFAULT` (как для push-сборок) или `BOOTLOADER=author bash scripts/apply.sh`.
- Артефакт: `sdcard-<вариант>-<тег>-<commit>`; файл образа:
  `…-sdcard-<вариант>-<commit>.img.gz`.
- Summary прогона содержит блок «Bootloader»: вариант, источник, SHA-256.
- `verify_image.sh` сверяет `boot.bin`, `u-boot.img`, `uboot.bin` в образе
  с файлами выбранного варианта.

## Как это попадает в образ

1. `scripts/fetch_uboot_component.sh` (для варианта с `COMPONENT` в `variant.env`, `mainline`)
   скачивает и проверяет пару из релиза Компонента по SHA-256 из
   `configs/uboot_component.env`, распаковывает файлы в `bootloader/mainline/`.
2. `scripts/apply.sh` читает `bootloader/<вариант>/variant.env`, сверяет
   `sha256sums` и копирует файлы варианта, общие `uboot_env*` и `files/uEnv.txt`
   в `<openwrt>/antminer/`.
3. Патч `0200` подменяет источники в `Build/zynq-sdcard` на `$(TOPDIR)/antminer/…`.
4. Образ получает FAT-раздел с `boot.bin`, `u-boot.img`, `uEnv.txt`,
   `uboot_env.bin`, `uboot_env_nand.bin`, `system.bit.gz`, `fit.itb`.

## Как заменить

Пара `mainline`:

1. Прогнать `081 component uboot` при необходимости; пару забрать из артефактов.
2. Проверить на плате по `docs/technical_notes/05_uboot_build.md` §7.5.
3. После приёмки вписать SHA-256 архива и размер релиза Компонента в
   `configs/uboot_component.env` (`VERSION`, `SIZE`), положить файлы в `mainline/`,
   пересчитать `sha256sums` (`bash scripts/update_expected_artifacts.sh`), обновить таблицу выше.
4. Вариант по умолчанию задаёт `BOOTLOADER_DEFAULT` в `configs/project.env`; при смене
   обновить и переменную репозитория `DEFAULT_BOOTLOADER` (050, имя прогона).

Пара `author` меняется только новым релизом автора: положить файлы в `author/`,
пересчитать `sha256sums`, обновить таблицу и `fork_changes.md`, пересобрать образ.

## Проверка

Из корня репозитория:

<!-- refscheck: allow -->
```bash
# контрольные суммы всех входных двоичных файлов сразу
sha256sum -c scripts/expected_artifacts.sha256

# либо только выбранный вариант
cd bootloader/author && sha256sum -c sha256sums
cd bootloader/mainline && sha256sum -c sha256sums
```

`boot.bin` начинается с векторов ARM (`fe ff ff ea` ×4), а не с заголовка Xilinx:
это готовый FSBL, а не bit-файл. Достоверная проверка — контрольная сумма;
машиночитаемый список — `scripts/expected_artifacts.sha256` в корне репозитория.

## Граница проверки

Проверено: размеры и SHA-256 файлов обоих вариантов, сборка пары `68`,
загрузка образа с вариантом `author` в QEMU, сверка файлов образа
в `verify_image.sh`, а для `mainline` — загрузка с карты и из NAND
на реальной плате 05.12.2026 (`46/0/2` с карты, `43/0/5` из NAND),
установка в NAND с проверкой чтением. Не проверено: независимое чтение
второй копии загрузчика (`nanddump` + `cmp`), аналоговый тракт звука
и электрические параметры.
