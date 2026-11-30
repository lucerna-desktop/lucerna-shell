#!/usr/bin/env bash
# O job hypr (camada 2 dos testes ponta a ponta): a sessão Lucerna de verdade
# num Hyprland de verdade, sobre o card do vkms que o ci.yml carrega no runner
# e passa ao contêiner (--device). Roda só no CI do GitHub (o dev/ci.sh recusa:
# precisaria do vkms no kernel da máquina).
#
# Sobe, numa pasta temporária (HOME e todas as XDG_* dentro dela): um D-Bus de
# sessão, o PipeWire e o WirePlumber isolados (ci/audio/), o logind falso
# (ci/logind-fake.sh, num barramento privado) e o lucernad; depois a sessão
# pelo caminho sem systemd: `lucerna-session` (a cópia do repositório, a base
# session/hypr/hyprland.lua), que sobe o Hyprland; a base chama o
# `lucerna-session ready`, que sobe o supervisor, que sobe o shell. O Hyprland
# usa o llvmpipe (LIBGL_ALWAYS_SOFTWARE) e o card do vkms (AQ_DRM_DEVICES,
# achado pelo ci/vkms-card.sh), sem seat (LIBSEAT_BACKEND=noop). Sem o
# settings.lua (o primeiro login).
#
# Depois da subida, as fases entre os marcadores "fases", cada uma começando
# pelo estado inicial (o supervisor rodando o shell e o shell respondendo):
# os atalhos com Super pelo teclado virtual (ci/vkey.py) e o atalho editado,
# o erro numa camada Lua do usuário, o supervisor (queda, modo de segurança,
# emergência, Ctrl+Alt+Delete) e o bloqueio (logind falso, queda bloqueada e
# o unlock do TTY). No fim, o `lucerna-session logout` encerra a sessão.
#
# Reprova com: o que não sobe (D-Bus, som, logind falso, lucernad, o Hyprland
# sem socket em 20 s, o shell do supervisor sem responder em 30 s, o
# settings.lua sem os atalhos em 15 s), cada asserção das fases, a sessão que
# não encerra em 15 s e aviso ou erro fora do ci/tolerated.txt em algum
# qs-*.log (todos os shells da sessão: os relançados, o do modo de segurança e
# o da emergência).
#
# Só encerra os próprios processos: o supervisor pelo pid dele (conferindo o
# cmdline), os grupos que o script criou e, por fim, os processos deste
# usuário com o XDG_RUNTIME_DIR da pasta temporária no ambiente (o foot, a
# emergência, o serviço que sobrou), nunca por nome. Uma falha no meio sai
# logo, com o summary.md e os logs: o supervisor é parado antes do Hyprland,
# para não relançar o shell.
#
# Saída em $CI_OUT: session.log, session-stdout.log, qs/qs-*.log, dbus.log,
# pipewire.log, wireplumber.log, lucernad.log, logind-fake.log,
# shots/NN-<passo>.png e summary.md (tabela passo, esperado, veio).
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=ci/lib.sh
. "$repo/ci/lib.sh"
# shellcheck source=ci/steps.sh
. "$repo/ci/steps.sh"
CMD_TIMEOUT=10

out=${CI_OUT:-$repo/ci-out}
mkdir -p "$out/shots" "$out/qs"
out=$(cd "$out" && pwd)
work=$(mktemp -d)
session_pid=""
dbus_pid=""
pipewire_pid=""
wireplumber_pid=""
lucernad_pid=""
logind_dir=""
n=0

# copy_logs: o session.log e os qs-*.log (sem cores) para $CI_OUT.
copy_logs() {
    local f
    cp "$work/state/lucerna/session.log" "$out/session.log" 2> /dev/null || true
    for f in "$work"/state/lucerna/shell/qs-*.log; do
        [ -e "$f" ] || continue
        sed 's/\x1b\[[0-9;]*m//g' "$f" > "$out/qs/${f##*/}"
    done
}

# own_pids: os processos deste usuário com o XDG_RUNTIME_DIR da pasta
# temporária no ambiente, fora este script (escrito por extenso: vale antes
# do export).
own_pids() {
    local dir
    for dir in /proc/[0-9]*; do
        [ -O "$dir" ] || continue
        [ "${dir#/proc/}" = "$$" ] && continue
        tr '\0' '\n' < "$dir/environ" 2> /dev/null | grep -qxF "XDG_RUNTIME_DIR=$work/run" && echo "${dir#/proc/}"
    done
    return 0
}

# stop_supervisor: TERM no supervisor (só se o pid é dele) e espera até 5 s.
stop_supervisor() {
    local pid="" cmdline
    read -r pid < "$work/run/lucerna/supervisor.pid" 2> /dev/null || true
    [[ $pid =~ ^[0-9]+$ ]] || return 0
    cmdline=$(tr '\0' ' ' < "/proc/$pid/cmdline" 2> /dev/null) || return 0
    [[ $cmdline == *"lucerna-session supervise"* ]] || return 0
    kill -TERM "$pid" 2> /dev/null || true
    for _ in $(seq 25); do
        kill -0 "$pid" 2> /dev/null || return 0
        sleep 0.2
    done
}

# shellcheck disable=SC2329 # chamada pelo trap
cleanup() {
    local pid
    stop_supervisor
    stop_group "$session_pid"
    stop_group "$lucernad_pid"
    if [ -n "$logind_dir" ]; then
        bash "$repo/ci/logind-fake.sh" stop "$logind_dir" || true
        cp "$logind_dir/lucerna-fake-logind.log" "$out/logind-fake.log" 2> /dev/null || true
    fi
    stop_group "$wireplumber_pid"
    stop_group "$pipewire_pid"
    stop_group "$dbus_pid"
    for pid in $(own_pids); do
        kill -TERM "$pid" 2> /dev/null || true
    done
    sleep 0.5
    for pid in $(own_pids); do
        kill -KILL "$pid" 2> /dev/null || true
    done
    copy_logs
    rm -rf "$work"
}
trap cleanup EXIT

summary_init "Hyprland (hypr)"

# shellcheck disable=SC2329 # chamada pelo fail
on_fail() {
    local last
    echo "--- últimas linhas do session.log ---" >&2
    tail -n 25 "$work/state/lucerna/session.log" >&2 2> /dev/null || true
    last=$(find "$work/state/lucerna/shell" -name 'qs-*.log' -printf '%T@ %p\n' 2> /dev/null | sort -n | tail -n 1 | cut -d' ' -f2-)
    if [ -n "$last" ]; then
        echo "--- últimas linhas do ${last##*/} ---" >&2
        tail -n 25 "$last" >&2 || true
    fi
}

export HOME="$work/home" XDG_RUNTIME_DIR="$work/run" XDG_CONFIG_HOME="$work/config" XDG_STATE_HOME="$work/state" \
    XDG_CACHE_HOME="$work/cache" XDG_DATA_HOME="$work/data"
install -d -m 700 "$XDG_RUNTIME_DIR"
mkdir -p "$HOME" "$work/bin"
cfg="$XDG_CONFIG_HOME/quickshell/lucerna"
copy_repo "$cfg" || fail "não consegui copiar o repositório para a pasta de configuração do shell"
# O lucerna-session da cópia no PATH: o `lucerna-session ready` da base e os
# binds (open terminal, power) acham o mesmo.
ln -s "$cfg/session/bin/lucerna-session" "$work/bin/lucerna-session"
export PATH="$work/bin:$PATH"
rt="$XDG_RUNTIME_DIR/lucerna"
# shellcheck disable=SC2034 # usado pelas fases
session_log="$XDG_STATE_HOME/lucerna/session.log"
settings="$XDG_CONFIG_HOME/lucerna/hypr/settings.lua"

if [ -e "$settings" ]; then
    row "primeiro login" "sem o settings.lua" "(existe)"
    fail "o settings.lua já existe antes da sessão ($settings)"
fi
row "primeiro login" "sem o settings.lua" "(não existe)"

start_session_bus
start_audio

logind_dir="$work/logind"
logind_bus=$(bash "$repo/ci/logind-fake.sh" start "$logind_dir") \
    || fail "o logind falso não subiu (veja logind-fake.log)"
row "logind falso" "o nome org.freedesktop.login1 em 10 s" "barramento privado"

lucernad_sock="$rt/lucernad.sock"
DBUS_SYSTEM_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/sem-sistema setsid env -u WAYLAND_DISPLAY lucernad serve > "$out/lucernad.log" 2>&1 &
lucernad_pid=$!
wait_until 10 test -S "$lucernad_sock" || fail "o lucernad não abriu $lucernad_sock em 10 s (veja lucernad.log)"
row "lucernad" "socket em 10 s" "lucerna/lucernad.sock"

card=$(bash "$repo/ci/vkms-card.sh" | grep -m 1 /card) || fail "o ci/vkms-card.sh não achou o card do vkms"
row "vkms" "um card" "$card"

# O ambiente da sessão (o Hyprland, o supervisor e o shell herdam). Sem o
# LUCERNA_DEV: o mod é o Super. As pausas do supervisor encurtadas (as
# variáveis de teste do session/lib/supervise.sh).
export LIBSEAT_BACKEND=noop AQ_DRM_DEVICES=$card LIBGL_ALWAYS_SOFTWARE=1 HYPRLAND_NO_CRASHREPORTER=1 \
    QT_QUICK_BACKEND=software LUCERNA_LOGIND_BUS=$logind_bus LUCERNA_CRASH_DELAYS="1 1 1" LUCERNA_CRASH_WINDOW=60
setsid lucerna-session > "$out/session-stdout.log" 2>&1 < /dev/null &
session_pid=$!

# wayland_socket: o primeiro wayland-* do XDG_RUNTIME_DIR e a instância do
# Hyprland, em $socket e $instance.
wayland_socket() {
    socket=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'wayland-*' -printf '%f\n' | sort | head -n 1)
    instance=$(find "$XDG_RUNTIME_DIR/hypr" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2> /dev/null | head -n 1)
    [ -n "$socket" ] && [ -n "$instance" ] && kill -0 "$session_pid" 2> /dev/null
}
if ! wait_until 20 wayland_socket; then
    row "Hyprland" "socket e instância em 20 s" "(não veio)"
    fail "o Hyprland não abriu o socket wayland-* e a pasta hypr/ em $XDG_RUNTIME_DIR em 20 s (veja session.log)"
fi
export WAYLAND_DISPLAY=$socket HYPRLAND_INSTANCE_SIGNATURE=$instance
version=$(timeout "$CMD_TIMEOUT" hyprctl version -j | python3 -I -c 'import json, sys; print(json.load(sys.stdin).get("tag", "?"))') \
    || fail "o hyprctl version falhou (veja session.log)"
row "Hyprland" "socket e hyprctl em 20 s" "$socket, $version"

shell_status() { lucerna-session shell status; }
current_qs() { cat "$rt/qs.pid" 2> /dev/null || true; }
shell_ready() { ipc panels get > /dev/null 2>&1; }
# newest_qs_log: o qs-*.log mais novo.
newest_qs_log() {
    find "$XDG_STATE_HOME/lucerna/shell" -name 'qs-*.log' -printf '%T@ %p\n' 2> /dev/null | sort -n | tail -n 1 | cut -d' ' -f2-
}
# status_is <estado>: o shell_status; o último fica em $status.
status_is() {
    status=$(shell_status 2> /dev/null || true)
    [ "$status" = "$1" ]
}
# shell_up: o supervisor rodando o shell, que carregou e responde.
shell_up() {
    local log
    status_is "supervised running" || return 1
    log=$(newest_qs_log)
    [ -n "$log" ] && grep -q "Configuration Loaded" "$log" && shell_ready
}
if ! wait_until 30 shell_up; then
    row "shell do supervisor" "supervised running e respondendo em 30 s" "${status:-(nada)}"
    fail "o shell do supervisor não ficou de pé em 30 s (shell status \"$status\"; veja session.log e o qs-*.log)"
fi
row "shell do supervisor" "supervised running e respondendo em 30 s" "$status"

if ! wait_until 15 grep -qF -- "-- [binds]" "$settings"; then
    row "atalhos aplicados" "o settings.lua com a seção binds em 15 s" "(não veio)"
    fail "o shell não gravou a seção binds no $settings em 15 s"
fi
row "atalhos aplicados" "o settings.lua com a seção binds em 15 s" "-- [binds]"
shot "$out/shots/00-sessao.png" || fail "o grim não capturou a sessão: $(why $?)"

# clients <classe>: quantas janelas da classe.
clients() {
    timeout "$CMD_TIMEOUT" hyprctl clients -j | python3 -I -c 'import json, sys; print(sum(1 for c in json.load(sys.stdin) if c.get("class") == sys.argv[1]))' "$1"
}
# active_ws: o id da área ativa.
active_ws() {
    timeout "$CMD_TIMEOUT" hyprctl activeworkspace -j | python3 -I -c 'import json, sys; print(json.load(sys.stdin).get("id"))'
}
# phase <nome>: o título da fase no summary e o estado inicial (o supervisor
# rodando o shell, que responde): uma queda da fase anterior não contamina.
phase() {
    printf '\n### %s\n\n| Passo | Esperado | Veio |\n| --- | --- | --- |\n' "$1" >> "$summary"
    if ! wait_until 15 shell_up; then
        row "estado inicial" "supervised running e o shell respondendo" "${status:-(nada)}"
        fail "fase $1: o estado inicial não veio em 15 s (shell status \"$status\")"
    fi
    row "estado inicial" "supervised running e o shell respondendo" "$status"
}
# shot_n <nome>: a captura numerada.
shot_n() {
    n=$((n + 1))
    shot "$out/shots/$(printf '%02d' "$n")-$1.png" || fail "o grim não capturou $1: $(why $?)"
}

# --- fases ---
# --- fim das fases ---

timeout "$CMD_TIMEOUT" lucerna-session logout > /dev/null 2>&1 || fail "o lucerna-session logout falhou"
session_gone() {
    ! kill -0 "$session_pid" 2> /dev/null && [ ! -s "$rt/supervisor.pid" ]
}
if ! wait_until 15 session_gone; then
    row "sessão encerrada" "o lucerna-session e o supervisor saem em 15 s" "(não saíram)"
    fail "depois do lucerna-session logout, a sessão ou o supervisor não saíram em 15 s"
fi
wait "$session_pid" 2> /dev/null || true
session_pid=""
row "sessão encerrada" "o lucerna-session e o supervisor saem em 15 s" "sim"

copy_logs
python3 "$repo/ci/logcheck.py" "$repo/ci/tolerated.txt" "$out"/qs/*.log \
    || fail "há avisos ou erros fora do ci/tolerated.txt (listados acima)"
echo "hypr: ok"
