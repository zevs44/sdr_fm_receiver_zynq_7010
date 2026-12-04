# Загрузчик

В репозитории два варианта загрузчика: `author/` — готовая пара автора прошивки,
`mainline/` — своя сборка из mainline U-Boot (появляется по плану
`01_docs/41_uboot_build_options.md`; до приёмки в образ не входит). Вариант
выбирается переменной `BOOTLOADER` (`author` по умолчанию) и манифестом
`variant.env` в каталоге варианта.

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

Источник — релиз `v1.0.0` (2026-08-16) репозитория
[alexsys87/sdr_fm_receiver_zynq_7010](https://github.com/alexsys87/sdr_fm_receiver_zynq_7010),
FAT-раздел образа `openwrt-zynq-s9-antminer_s9-ext4-sdcard.img.xz`.

`boot.bin` совпадает байт-в-байт с версией из overlay-сборки автора
(`Antminer_S9-boot.bin`), то есть FSBL у обоих его проектов один.

## Как это попадает в образ

1. `scripts/apply.sh` читает `bootloader/<вариант>/variant.env`, сверяет
   `sha256sums` и копирует файлы варианта, общие `uboot_env*` и `files/uEnv.txt`
   в `<openwrt>/antminer/`.
2. Патч `0200` подменяет источники в `Build/zynq-sdcard` на `$(TOPDIR)/antminer/…`.
3. Образ получает FAT-раздел с `boot.bin`, `u-boot.img`, `uEnv.txt`,
   `uboot_env.bin`, `uboot_env_nand.bin`, `system.bit.gz`, `fit.itb`.

## Как заменить

Пара `mainline` собирается workflow `68 uboot build` из `08_uboot_src/`; порядок
и приёмка — `01_docs/41_uboot_build_options.md` §7. Пара `author` заменяется
только новым релизом автора: положить файлы в `author/`, пересчитать
`sha256sums` (`bash scripts/update_expected_artifacts.sh`), обновить таблицу выше
и `fork_changes.md`, пересобрать образ.

## Проверка

Из корня репозитория:

```bash
# контрольные суммы всех входных двоичных файлов сразу
sha256sum -c scripts/expected_artifacts.sha256

# либо только выбранный вариант
cd bootloader/author && sha256sum -c sha256sums
```

`boot.bin` начинается с векторов ARM (`fe ff ff ea` ×4), а не с заголовка Xilinx:
это готовый FSBL, а не bit-файл. Достоверная проверка — контрольная сумма;
машиночитаемый список — `scripts/expected_artifacts.sha256` в корне репозитория.
