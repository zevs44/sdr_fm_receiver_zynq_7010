# Патчи к дереву OpenWrt

Накладываются по порядку имён файлов скриптом `scripts/apply.sh` на чистое дерево
`openwrt/openwrt`, склонированное по тегу из `.openwrt-version`.

| Файл | Что делает | Источник |
|---|---|---|
| `0001_openwrt_backport_antminer_s9.patch` | Поддержка платы Bitmain Antminer S9: `uboot-zynq` (сборка U-Boot + патч SD-boot), `board.d/02_network`, устройство в `image/Makefile`, два DTS-патча (PS) | upstream, автор Zoltan HERPAI |
| `0200_zynq_sdcard_bitstream_and_uenv.patch` | В `Build/zynq-sdcard`: копирование `system.bit.gz` и окружений U-Boot (`uboot_env.bin`, `uboot_env_nand.bin`) в FAT-раздел и подмена `uEnv.txt` на наш (с `fpga loadb`). Свои переменные образа (`BOOTBIN_FILE` и др.) добавлены в `DEVICE_VARS` — без этого `Device/Export` берёт значение последнего описанного устройства | наш патч |
| `0300_zynq_antminer_s9_pl.patch` | Узлы PL в DTS: `axi_i2s_adi@43c00000`, `fm-radio@43c60000`, `audio_clock`, `sound` | наш патч: без узлов нет `/dev/radio0` и ALSA-карты |
| `0310_zynq_antminer_s9_nand.patch` | Таблица разделов NAND в DTS: `boot`, `uboot`, `fpga`, `uboot_env`, `kernel`, `rootfs` | наш патч: без меток `/proc/mtd` пуст и `nand_install` не находит разделы |
| `0320_zynq_antminer_s9_led.patch` | Третий индикатор PS `s9:red:inner` на MIO15 | наш патч: бэкпорт объявляет два индикатора, третий пин на плате есть |
| `0330_zynq_antminer_s9_input.patch` | Кнопки `reset` (MIO47, `0x198`) и `ip_get` (MIO51, `0x168` `KEY_VENDOR`) как `gpio-keys`, зуммер MIO39 как `s9:buzzer`, узел `adc` включён | наш патч: кнопки и зуммер распаяны, но не объявлены; XADC даёт температуру |
| `0340_zynq_disable_input_keys.patch` | Выключает `CONFIG_KEYBOARD_GPIO` и `CONFIG_KEYBOARD_GPIO_POLLED` | наш патч: иначе встроенный драйвер забирает `gpio-keys`, и `gpio-button-hotplug` не получает событий |
| `0345_zynq_led_triggers.patch` | Включает `LEDS_TRIGGER_DEFAULT_ON`, `TIMER`, `HEARTBEAT` в конфиге ядра | наш патч: триггеров нет в конфиге цели, пакетов для них в 25.12 не существует |
| `0350_zynq_sd_card_detect.patch` | `cd-gpios` (MIO46) в узле `sdhci0`; `wp-gpios` не объявлен | наш патч: без `cd-gpios` карта не определяется; `wp-gpios` в QEMU читался как защита записи |
| `0400_zynq_nand_feature.patch` | Признак `nand` в `FEATURES` цели | наш патч: открывает штатные `ubi-utils`/`nand-utils` |
| `0500_zynq_sound_config.patch` | `CONFIG_SOUND` и `CONFIG_SND*`: ALSA SoC, ADI AXI-I2S, simple-card, SPDIF | наш патч: без `CONFIG_SOUND` kconfig отбрасывает `SND*` без сообщения |
| `0600_zynq_nand_config.patch` | `CONFIG_MTD_RAW_NAND`, `CONFIG_MTD_NAND_PL35X`, `CONFIG_PL353_SMC`, `CONFIG_MTD_UBI`, `CONFIG_UBIFS_FS`, `CONFIG_DEVMEM` | наш патч: драйвер NAND скрыт за `MTD_RAW_NAND`; без UBI/UBIFS `nand_install` не смонтирует том; `/dev/mem` нужен `fmtx` и `fm_radio` для регистров PL |

## Почему бэкпорт, а не сборка из master

Поддержка платы появилась в OpenWrt уже после выхода ветки 25.12.
Собирать из master — значит зависеть от нестабильной ветки. Бэкпорт проверен: патч
`0001` ложится на файлы ветки `openwrt-25.12` без конфликтов.

> **Когда плата появится в стабильной ветке** (ожидаемо 26.x), патч `0001` перестанет
> ложиться: `apply.sh` упадёт с `патч не ложится`. Тогда его удалить, оставив только
> DTS-патчи, которых нет в upstream (если такие остались), а `0200` пересобрать на новой
> базе. Список файлов в шаге «Audit patch layer» (`01_build.yml`) тоже обновить.

## Что в бэкпорте есть и чего нет

Есть — только PS: Ethernet, NAND, SD, UART, LED, память.

Нет — всё, что делает плату FM-приёмником:

- узлов PL в device tree (`fm-radio`, `axi_i2s_adi`, `sound`);
- загрузки битстрима;
- наших пакетов (они подключаются как feed, а не патчем).

Узлы PL добавляются патчем `0300_zynq_antminer_s9_pl.patch`.

## `0350_zynq_sd_card_detect.patch` — определение карты microSD

Добавляет в узел `&sdhci0`:

```
	cd-gpios = <&gpio0 46 0x1>;
```

Переключатель определения карты разведён на MIO46 (`CD_SW`), внешних проводов
не нужно (даташит, строки 248–249). Полярность подтверждена на плате 2026-12-01:
карта определяется при загрузке и при вставке на ходу; свойство объявлено
активным низким уровнем (`0x1`).

`wp-gpios` (MIO50, `CD_WP`) в патче **не объявляется**: в эмуляторе линия
читалась как сработавшая защита записи, и корень
не монтировался (`mmcblk0 … (ro)`, `error -30`). Загрузочной карте защита записи
не нужна; при необходимости её добавляют отдельным патчем после замера полярности.

Риск: при обратной полярности CD ядро решит, что карты нет, и плата не загрузится
с этой же карты. Откат — перезаписать карту образом `efd8850` из артефакта прогона
`46053510147` и заменить `0x1` на `0x0`.

### Проверка полярности (2 минуты, без пересборки)

`devmem` пишет в SLCR и GPIO напрямую; после перезагрузки значения сбрасываются.

```sh
devmem 0xF80007B8 32 0x00010001     # MIO_PIN_46: вход с подтяжкой
devmem 0xF80007C8 32 0x00010001     # MIO_PIN_50
devmem 0xE000A044 32                # GPIO_DATA_RO_1
```

Бит 14 — MIO46 (карта), бит 18 — MIO50 (защита; в патче не используется). При
вставленной карте бит 14 равен 0, если `0x1` верен. После загрузки: `dmesg | grep mmc`,
вставка и извлечение карты на ходу.

## Как добавить патч

1. Сделать изменение в чистом дереве OpenWrt нужной версии.
2. `git diff > ../target_patches/NNNN_короткое-имя.patch` (нумерация — по порядку применения).
3. Проверить: `cd openwrt && git apply --check -p1 ../target_patches/NNNN_*.patch`.
4. Записать изменение в `fork_changes.md`.

## Если патч перестал ложиться

`apply.sh` останавливается с кодом 1 и печатает имя патча. Это происходит при смене
версии OpenWrt. Порядок действий:

```bash
cd openwrt
git apply --check -p1 ../target_patches/0001_openwrt_backport_antminer_s9.patch
# посмотреть, какие строки не совпали, и пересобрать патч на новой базе
```
