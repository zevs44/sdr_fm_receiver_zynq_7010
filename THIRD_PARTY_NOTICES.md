# Сторонние компоненты

> Уведомления о сторонних двоичных файлах и текстах репозитория (RN-014).
> Файл заводится, только если репозиторий поставляет чужие файлы: образы,
> прошивки, патчи, архивы.
>
> Лицензия продукта: «все права защищены» (UNLICENSED), правообладатель: zevs44 (см. `LICENSE`).
> Граница: собственный код и документация продукта — под лицензией продукта;
> сторонние компоненты ниже — под своими лицензиями.

## Компоненты

| Компонент | Файлы | Лицензия | Источник и версия |
|---|---|---|---|
| Загрузчик автора: FSBL, U-Boot 2025.01 для SD, U-Boot 2016.03 для NAND, окружение | `bootloader/author/boot.bin`, `bootloader/author/u-boot.img`, `bootloader/author/uboot.bin`, `bootloader/author/uboot_env.bin`, `bootloader/author/uboot_env_nand.bin` | не указана: файла лицензии в исходном репозитории нет | релиз `v1.0.0` (16.08.2026) `alexsys87/sdr_fm_receiver_zynq_7010`; `uboot.bin` — `alexsys87/Antminer_S9_OpenWRT` |
| U-Boot 2026.10 (mainline): SPL и U-Boot для SD и NAND | `bootloader/mainline/boot.bin`, `bootloader/mainline/u-boot.img`, `bootloader/mainline/uboot.bin` | GPL-2.0; текст — `uboot_src/LICENSE`; исходник — https://github.com/u-boot/u-boot (commit `5508406582f6f7120dce0c4b3059819a41788db2`); рецепт основан на https://github.com/BlackF1re/atlantian (GPL-2.0) | U-Boot 2026.10, сборка форка (`uboot_src/`, конвейер `081 component uboot`) |
| Патчи пакета csdr (OpenWrt-сборка и дополнения форка) | `packages/csdr/patches/001-fastddc-static-inline.patch`, `packages/csdr/patches/002-nmux-sys-select.patch`, `packages/csdr/patches/003-csdr-neon-debug-format.patch`, `packages/csdr/patches/004-convert-s24-buffer-order.patch`, `packages/csdr/patches/005-convert-s24-endianness.patch`, `packages/csdr/patches/006-fm-stereo-and-upsample-tools.patch` | BSD-3-Clause, GPL-3.0-or-later; исходник — https://github.com/ha7ilm/csdr | csdr 2019.02.27, commit `6ef2a74206887155290a54c7117636f66742f858` |
| Патчи пакета csdr2 | `packages/csdr2/patches/001-neon-cross-compile.patch`, `packages/csdr2/patches/002-fm-stereo-and-upsample-tools.patch` | BSD-3-Clause, GPL-3.0-or-later; исходник — https://github.com/jketterl/csdr | csdr 0.19.0, commit `1f15b8c5177cb348602da19e82bf0d62426ab8eb` |
| Патч пакета liquid-dsp | `packages/liquid-dsp/patches/001-cmake-skip-simd-detection-when-cross-compiling.patch` | MIT | liquid-dsp 1.7.0, https://github.com/jgaeddert/liquid-dsp |
| Патч пакета v4l-utils-new | `packages/v4l-utils-new/patches/020-musl.patch` | GPL-2.0-or-later; libv4l — LGPL-2.1-or-later; исходник — https://git.linuxtv.org/v4l-utils.git | v4l-utils 1.30.1, https://linuxtv.org/downloads/v4l-utils |
| Патч OpenWrt: бэкпорт поддержки платы Antminer S9 | `target_patches/0001_openwrt_backport_antminer_s9.patch` | GPL-2.0; исходник — https://github.com/openwrt/openwrt | upstream-коммит `e050bb79462219a535018c0e8022a9bcbd58b791` (автор Zoltan HERPAI), ветка `openwrt-25.12` |
| Патчи дерева OpenWrt (форк) | `target_patches/0200_zynq_sdcard_bitstream_and_uenv.patch`, `target_patches/0300_zynq_antminer_s9_pl.patch`, `target_patches/0310_zynq_antminer_s9_nand.patch`, `target_patches/0320_zynq_antminer_s9_led.patch`, `target_patches/0330_zynq_antminer_s9_input.patch`, `target_patches/0340_zynq_disable_input_keys.patch`, `target_patches/0345_zynq_led_triggers.patch`, `target_patches/0350_zynq_sd_card_detect.patch`, `target_patches/0400_zynq_nand_feature.patch`, `target_patches/0500_zynq_sound_config.patch`, `target_patches/0600_zynq_nand_config.patch` | GPL-2.0 (изменяемое дерево OpenWrt); исходник — https://github.com/openwrt/openwrt | форк `zevs44/sdr_fm_receiver_zynq_7010`, ветка `openwrt-25.12`, закреплённая версия — `.openwrt-version` |
| Штатный битстрим FPGA (дизайн автора) | `bitstream/system.bit.gz` | не указана: файла лицензии в исходном репозитории нет | релиз `v1.0.0` (16.08.2026) `alexsys87/sdr_fm_receiver_zynq_7010`, FAT-раздел образа |

## Что требуется при передаче

- Для компонента под GPL — текст лицензии и адрес соответствующего исходника.
- Уведомления об авторстве во внешних файлах не удаляются: копия чужого дерева
  остаётся байт-в-байт (NV-006).
- Лицензии компонентов не пересказываются в заметках к релизу: там указывается,
  что они действуют по своим лицензиям (RN-011).

## Граница проверки

- Проверено: `check_licenses.js` называет сторонний файл без строки таблицы
  и отсутствие `LICENSE` у публикуемого проекта.
- Не проверено: соответствие названной лицензии содержимому файла — это ревью
  при передаче результата.
