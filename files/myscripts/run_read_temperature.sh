#!/bin/sh
#
# read_temp.sh — температура кристалла Zynq-7010 из внутреннего XADC.
#
# Узел adc включён в дерево устройства платы (target_patches/0330), драйвер
# CONFIG_XILINX_XADC встроен в ядро. Устройство IIO называется xadc;
# температура в миллиградусах = (raw + offset) * scale.
#
# Запуск: /myscripts/run_read_temperature.sh
# Код возврата: 0 — значение прочитано, 1 — устройство XADC или файл не найден.
# Сообщения консоли — на английском (WC-006): их читает и человек, и конвейер.

dev=""
for d in /sys/bus/iio/devices/iio:device*; do
	[ -r "$d/name" ] || continue
	if [ "$(cat "$d/name" 2>/dev/null)" = "xadc" ]; then
		dev="$d"
		break
	fi
done

if [ -z "$dev" ]; then
	echo "FAIL: no IIO device named xadc (adc node missing or CONFIG_XILINX_XADC disabled)" >&2
	exit 1
fi

raw="$(cat "$dev/in_temp0_raw")" || {
	echo "FAIL: cannot read $dev/in_temp0_raw" >&2
	exit 1
}
offset="$(cat "$dev/in_temp0_offset")" || {
	echo "FAIL: cannot read $dev/in_temp0_offset" >&2
	exit 1
}
scale="$(cat "$dev/in_temp0_scale")" || {
	echo "FAIL: cannot read $dev/in_temp0_scale" >&2
	exit 1
}

awk -v r="$raw" -v o="$offset" -v s="$scale" \
	'BEGIN { printf "XADC: die temperature %.1f C (raw %s, offset %s, scale %s)\n", (r + o) * s / 1000, r, o, s }'
