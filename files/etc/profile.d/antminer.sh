#!/bin/sh
# Настройки интерактивной оболочки образа Antminer S9.
# Подключается из /etc/profile через /etc/profile.d/*.sh; для неинтерактивных
# сессий выходит сразу, чтобы не менять окружение скриптов.

[ -z "$PS1" ] && return

# TERM не перезаписывается: на последовательной консоли значение своё,
# xterm-256color подставляется только когда переменная пуста.
[ -n "$TERM" ] || export TERM=xterm-256color
export EDITOR=/usr/bin/nano
if command -v less >/dev/null 2>&1; then
	export PAGER=less
else
	export PAGER=more
fi

# ash переменные истории не использует; строки оставлены для bash,
# если он появится в образе.
export HISTCONTROL=ignoreboth:erasedups
export HISTIGNORE='ls:ps:history*'
export HISTTIMEFORMAT='%d.%m.%Y %H:%M:%S: '

# Цветные варианты включаются только при поддержке: busybox опций не знает.
if grep --version 2>/dev/null | grep -q 'GNU grep'; then
	alias grep='grep --color=auto'
fi
if diff --version 2>/dev/null | grep -q 'GNU diffutils'; then
	alias diff='diff --color=auto'
fi
if ip -color=auto link show >/dev/null 2>&1; then
	alias ip='ip -color=auto'
fi
if bridge -color=auto link show >/dev/null 2>&1; then
	alias bridge='bridge -color=auto'
fi

alias ll='ls -l'
