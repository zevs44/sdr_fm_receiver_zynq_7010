# Узлы PL в дереве устройства

> Дата последнего обновления: 20.12.2026.

> Инженерная заметка о том, как ядро видит радиотракт и звук на FPGA:
> откуда брать узлы DTS, сверка адресов с `design_1.bd` и проверка на плате.
> Сверено 24.11.2026 по `design_1.bd` и дереву устройств из образа автора
> v1.0.0 (16.08.2026).

**Содержание**

- [1. Откуда брать узлы](#1-откуда-брать-узлы)
- [2. Адреса: сверка с `design_1.bd`](#2-адреса-сверка-с-design_1bd)
- [3. Что переносим в наш DTS](#3-что-переносим-в-наш-dts)
- [4. Как добавить в сборку](#4-как-добавить-в-сборку)
- [5. Как проверить](#5-как-проверить)
- [6. Ограничения](#6-ограничения)
- [Граница проверки](#граница-проверки)

## 1. Откуда брать узлы

Второй репозиторий автора (`Antminer_S9_OpenWRT`) для этого **не подходит**: его
`zynq-s9.dts` описывает PL майнерского дизайна (`chain8-work-rx`,
`miner-glitch-monitor`, `generic-uio`), а не радиотракт.

Правильный источник — **дерево устройств из образа автора `sdr_fm_receiver`
v1.0.0** (16.08.2026). В нём есть готовые узлы `fm-radio`, `axi_i2s_adi`,
`audio_clock`, `sound`, `playback-codec`, `capture-codec`; сам блоб лежит внутри
`fit.itb` образа.

**От пересборки Vivado это не зависит.** Добавляются только выходные порты
I2S — адреса AXI-блоков не меняются, поэтому узлы автора остаются верными.

## 2. Адреса: сверка с `design_1.bd`

| Блок | Адрес в `design_1.bd` | Узел в дереве автора |
|---|---|---|
| `axi_i2s_adi_0` | `0x43C00000`, 64K | `axi_i2s_adi@43c00000` — совпадает |
| `axi_sdr_fm_0` | `0x43C60000`, 4K | `fm-radio@43c60000` — совпадает |
| `i2s_axi_mux_top_0` | `0x43C80000`, 4K | узла нет — управляется из userspace (`devmem`) |
| `fm_transmitter_axi_0` | `0x43C90000`, 4K | узла нет — управляется из userspace (`devmem`) |

В дереве автора есть ещё `axi-sdr-fm@43c70000` (`custom,axi-sdr-fm`) — **в нашем
дизайне такого блока нет**, узел не переносится.

## 3. Что переносим в наш DTS

Файл: `target/linux/zynq/files/arch/arm/boot/dts/xilinx/zynq-antminer-s9.dts` <!-- pathcheck: allow -->
(его создаёт патч `0001`). Узлы кладутся в `amba_pl` (или `axi` — как принято в
нашем DTS), ссылки на тактирование и DMA — на существующие узлы.

```dts
audio_clock: audio_clock {
    compatible = "fixed-clock";
    #clock-cells = <0>;
    clock-frequency = <12288000>;      /* 48 кГц × 256, 0xBB8000 */
};

axi_i2s_adi: axi_i2s_adi@43c00000 {
    compatible = "adi,axi-i2s-1.00.a";
    reg = <0x43c00000 0x10000>;
    clock-names = "axi", "ref";
    clocks = <&clkc 15>, <&audio_clock>;   /* axi = 50 МГц, ref = 12.288 МГц */
    xlnx,bclk-pol = <0>;
    xlnx,dma-type = <1>;
    xlnx,has-rx = <1>;
    xlnx,has-tx = <1>;
    xlnx,lrclk-pol = <0>;
    xlnx,num-ch = <1>;
    xlnx,s00-axi-addr-width = <0x10>;
    xlnx,s00-axi-data-width = <0x20>;
    xlnx,slot-width = <0x18>;
    dmas = <&dmac_s 0>, <&dmac_s 1>;
    dma-names = "tx", "rx";
    #sound-dai-cells = <0>;
    status = "okay";
};

fm_radio: fm-radio@43c60000 {
    compatible = "xlnx,zynq-fm-radio-1.0";
    reg = <0x43c60000 0x1000>;
    status = "okay";
};

playback_codec: playback-codec {
    compatible = "linux,spdif-dit";
    #sound-dai-cells = <0>;
};

capture_codec: capture-codec {
    compatible = "linux,spdif-dir";
    #sound-dai-cells = <0>;
};

sound {
    compatible = "simple-audio-card";
    #address-cells = <1>;
    #size-cells = <0>;
    simple-audio-card,name = "audio";
    simple-audio-card,widgets = "Line", "Line Out Jack", "Headphone", "Out Jack";
    simple-audio-card,routing = "Out Jack", "spdif-out";
    simple-audio-card,format = "i2s";
    simple-audio-card,mclk-fs = <256>;

    simple-audio-card,dai-link@0 {
        reg = <0>;
        format = "i2s";
        cpu { sound-dai = <&axi_i2s_adi>; };
        codec { sound-dai = <&playback_codec>; };
    };
    simple-audio-card,dai-link@1 {
        reg = <1>;
        format = "i2s";
        cpu { sound-dai = <&axi_i2s_adi>; };
        codec { sound-dai = <&capture_codec>; };
    };
};
```

Номера `clkc`/`dmac_s` и порядок DMA-каналов берутся из нашего DTS; в дереве автора
это phandles `0x1`/`0xf`/`0x12`/`0x13`. Если имена отличаются — сверить с
`zynq-antminer-s9.dts`, а не копировать вслепую.

## 4. Как добавить в сборку

1. Узлы уже добавлены патчем `target_patches/0300_zynq_antminer_s9_pl.patch`
   (он создаёт `target/linux/zynq/patches/0003-dts-antminer-s9-pl.patch` <!-- pathcheck: allow -->).
2. Звук в ядре включается патчем `target_patches/0500_zynq_sound_config.patch`:
   он добавляет в `target/linux/zynq/config-6.12` <!-- pathcheck: allow --> символы `CONFIG_SND`,
   `CONFIG_SND_SOC`, `CONFIG_SND_SOC_ADI`, `CONFIG_SND_SOC_ADI_AXI_I2S`,
   `CONFIG_SND_SIMPLE_CARD`, `CONFIG_SND_SOC_SPDIF`. Без них узлы DTS
   бесполезны — драйверы не собраны. Символы `CONFIG_KERNEL_*` в `.config`
   не годятся: `defconfig` их выбрасывает.
3. Пересобрать образ в CI: `gh workflow run 010_build.yml`.
4. Проверить на плате (см. ниже).

Пересборка **нужна**: DTB и модули компилируются в образ. Vivado для этого не нужен.

## 5. Как проверить

На загруженной плате:

```sh
dmesg | grep -iE "fm_radio|axi-i2s|asoc|simple-audio"
#   fm_radio: probe успешен; «no platform device» = узла нет
ls /sys/bus/platform/drivers/zynq-fm-radio/     # должно быть устройство
ls /proc/device-tree | grep -iE "fm-radio|axi_i2s|audio_clock|sound"
ls /dev/radio0                                   # V4L2-тюнер
cat /proc/asound/cards                           # карта «audio»
aplay -l                                         # устройства воспроизведения
```

Если узлы есть, но драйвер не привязался — смотреть `dmesg` на несовпадение
`compatible` или ошибку тактирования.

## 6. Ограничения

- PL-часть в QEMU не эмулируется — проверка только на плате.
- `i2s_axi_mux` и `fm_transmitter` управляются записью в регистры из userspace
  (`devmem 0x43C80000 …`, `0x43C90000`), узлов в DTS им не нужно.
- Если наш битстрим изменит адреса AXI-блоков (не планируется), узлы придётся
  поправить по `design_1.bd` после сборки.

## Граница проверки

Проверено: узлы DTS и адреса по исходникам.
Не проверено: адреса на текущем битстриме и плате.
Для результата это означает: адреса верны для указанной сборки; смена битстрима требует сверки.
