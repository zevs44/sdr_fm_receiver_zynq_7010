# Сборка mainline U-Boot

Рецепт сборки пары загрузчика для Antminer S9 (Zynq-7010): SPL `boot.bin`,
`u-boot.img` для SD и `uboot.bin` для NAND. В образ входит через
`bootloader/mainline/`; выбор варианта — `BOOTLOADER=author|mainline`
(`scripts/apply.sh`). Устройство решения и приёмка — `docs/technical_notes/05_uboot_build.md` §7.

## Содержание

- [Источник и лицензия](#источник-и-лицензия)
- [Вход](#вход)
- [Запуск](#запуск)
- [Что проверяет сборка](#что-проверяет-сборка)
- [Обновление](#обновление)
- [Граница проверки](#граница-проверки)

## Источник и лицензия

Основа — проект [BlackF1re/atlantian](https://github.com/BlackF1re/atlantian)
(GPL-2.0): скрипты подготовки и патча, фрагменты SPL-ридера NAND. Файлы перенесены
с сохранением смысла, имена приведены к закону имён проекта
(`prepare_uboot_source.sh`, `patch_uboot_nand.sh`, `uboot_zynq_spl_*.inc`).
Текст лицензии — [`LICENSE`](LICENSE). Изменённые файлы распространяются на тех
же условиях GPL-2.0; исходники atlantian доступны по ссылке выше.

## Вход

- `config/uboot.env` — версия, commit, репозиторий, defconfig и `BOOTCOMMAND`.
- `config/nand_layout.env` — раскладка NAND платы: разделы, размер слота U-Boot.

Commit закреплён; обновление — отдельный коммит `config/uboot.env`, прогон
`081 component uboot` и новая приёмка на плате (Q68, Q77). Автоматически версия
не меняется.

## Запуск

```bash
bash uboot_src/scripts/build_uboot.sh
```

Нужны `gcc-arm-linux-gnueabihf`, `bison`, `flex`, `libssl-dev`, `bc`, `python3`.
В CI это делает `081_component_uboot.yml`. Результат — `out/bootloader/`:
`boot.bin`, `u-boot.img`, `uboot.bin`, `u-boot.commit`, `u-boot.version`,
`sha256sums`.

## Что проверяет сборка

- SPL не больше `0x30000` байт; `u-boot.img` не больше слота NAND.
- В SPL есть признак NAND-драйвера (`Micron on-die ECC`) — его ищет
  `nand_install`.
- `.config` содержит заявленные символы, `BOOTCOMMAND` попал в `u-boot.img`.

QEMU загрузчик не проверяет: `qemu_smoke.sh` грузит ядро напрямую. Приёмка —
SD-карта и NAND на реальной плате (BL-002, `docs/technical_notes/05_uboot_build.md` §7.5).

## Обновление

1. Изменить `UBOOT_VERSION` и `UBOOT_COMMIT` в `config/uboot.env`.
2. Прогнать `081 component uboot`: конвейер публикует Компонент — релиз
   `uboot-mainline-<коммит>` с архивом и `component-ref.txt`.
3. Приёмка на плате по `docs/technical_notes/05_uboot_build.md` §7.5.
4. После приёмки вписать SHA-256 архива и размер релиза в
   `configs/uboot_component.env` (`VERSION`, `SIZE`) и закоммитить пару в
   `bootloader/mainline/`; пересчитать `sha256sums` варианта.

## Граница проверки

Проверено: сборка пары, статические контракты и сверка хешей.
Не проверено: загрузка на реальной плате и NAND.
Для результата это означает: пара готова к приёмке, но не признана рабочей.
