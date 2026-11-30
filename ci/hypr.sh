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

# copy_logs: o session.log e os qs-*.log (sem cores) para $CI_OUT. O
# supervisor guarda só os 5 últimos qs-*.log: a cópia vai também no começo de
# cada fase e antes de cada queda, para o logcheck do fim ver todos.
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
        [ -r "$dir/environ" ] || continue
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
    copy_logs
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
# Fase "atalhos": as teclas com Super pelo teclado virtual (o keymap "us"
# completo do ci/vkey.py dispara os binds do Hyprland), primeiro os da base e
# do shell, depois um atalho editado pelo caminho real do shell (o
# Config.shellShortcuts que a página de Atalhos grava; o InputState escreve a
# seção binds do settings.lua e manda o Lua ao Hyprland): a tecla editada age
# e a da base não.
# foot_is <n>: quantas janelas do foot; o último fica em $foot.
foot_is() {
    foot=$(clients foot 2> /dev/null || true)
    [ "$foot" = "$1" ]
}
# keys_foot <teclas> <n> <passo>: manda as teclas e espera n janelas do foot.
keys_foot() {
    vkey key "$1" || fail "o teclado virtual não mandou $1: $(why $?)"
    wait_until 5 foot_is "$2" || true
    row "$3" "$2 janela(s) do foot em 5 s" "${foot:-(nada)}"
    [ "$foot" = "$2" ] || fail "$3: depois de $1, $foot janela(s) do foot; o esperado era $2"
}
# ws_is <id>: a área ativa; a última fica em $ws.
ws_is() {
    ws=$(active_ws 2> /dev/null || true)
    [ "$ws" = "$1" ]
}
# ws_count <id>: quantas janelas na área.
ws_count() {
    timeout "$CMD_TIMEOUT" hyprctl clients -j | python3 -I -c 'import json, sys; print(sum(1 for c in json.load(sys.stdin) if c.get("workspace", {}).get("id") == int(sys.argv[1])))' "$1"
}
# moved_to_1: as duas janelas na área 1 (e nenhuma na 2).
moved_to_1() {
    moved="área 1: $(ws_count 1), área 2: $(ws_count 2)"
    [ "$moved" = "área 1: 2, área 2: 0" ]
}
phase "atalhos"
keys_foot super+Return 1 "Super+Return abre o terminal"
active=$(timeout "$CMD_TIMEOUT" hyprctl activewindow -j | python3 -I -c 'import json, sys; print(json.load(sys.stdin).get("class", ""))') || true
row "Super+Return abre o terminal" "o foot com o foco" "${active:-(nada)}"
[ "$active" = foot ] || fail "o foot abriu, mas a janela ativa é \"$active\""
vkey key super+2 || fail "o teclado virtual não mandou super+2: $(why $?)"
wait_until 5 ws_is 2 || true
row "Super+2 vai à área 2" "área ativa 2 em 5 s" "${ws:-(nada)}"
[ "$ws" = 2 ] || fail "depois de super+2, a área ativa é $ws; o esperado era 2"
keys_foot super+Return 2 "Super+Return na área 2"
vkey key super+shift+1 || fail "o teclado virtual não mandou super+shift+1: $(why $?)"
wait_until 5 moved_to_1 || true
row "Super+Shift+1 move a janela" "as duas na área 1 em 5 s" "$moved"
[ "$moved" = "área 1: 2, área 2: 0" ] || fail "depois de super+shift+1, $moved; o esperado eram as duas na área 1"
vkey key super+1 || fail "o teclado virtual não mandou super+1: $(why $?)"
wait_until 5 ws_is 1 || fail "depois de super+1, a área ativa é $ws; o esperado era 1"
keys_foot super+q 1 "Super+Q fecha a janela"
keys_foot super+q 0 "Super+Q fecha a outra"
vkey key super || fail "o teclado virtual não mandou o Super sozinho: $(why $?)"
panel_is() {
    got=$(ipc panels get 2> /dev/null || true)
    [ "$got" = "$1" ]
}
wait_until 5 panel_is launcher || true
row "Super sozinho abre o lançador" "launcher em 5 s" "${got:-(nenhum)}"
[ "$got" = launcher ] || fail "depois do Super sozinho, o panels get trouxe \"$got\"; o esperado era launcher"
shot_n super-lancador
ipc panels close > /dev/null || fail "ipc call panels close falhou: $(why $?)"
wait_until 5 panel_is "" || fail "o lançador não fechou em 5 s"
# O atalho editado: o terminal no Super+Y (tecla livre nos padrões do shell).
set_config '{"shellShortcuts": {"terminal": [{"mods": "SUPER", "trigger": "y"}]}}'
if ! wait_until 10 grep -qF '"SUPER + y"' "$settings"; then
    row "atalho editado" "SUPER + y no settings.lua em 10 s" "(não veio)"
    fail "o shell não gravou o atalho editado (SUPER + y) no settings.lua em 10 s"
fi
row "atalho editado" "SUPER + y no settings.lua em 10 s" "SUPER + y"
# O shell manda o bind ao Hyprland e grava o arquivo por caminhos separados:
# a tecla só vai depois de o bind valer no próprio Hyprland.
# super_y_bound: há um bind Super+Y no `hyprctl binds -j`.
super_y_bound() {
    timeout "$CMD_TIMEOUT" hyprctl binds -j 2> /dev/null | python3 -I -c '
import json, sys
binds = json.load(sys.stdin)
sys.exit(0 if any(str(b.get("key", "")).lower() == "y" and b.get("modmask") == 64 for b in binds) else 1)'
}
wait_until 10 super_y_bound || fail "o bind Super+Y não apareceu no hyprctl binds em 10 s (o settings.lua já o tinha)"
row "atalho editado" "o bind Super+Y no Hyprland em 10 s" "sim"
keys_foot super+y 1 "atalho editado: Super+Y abre o terminal"
vkey key super+Return || fail "o teclado virtual não mandou super+Return: $(why $?)"
# Aqui a espera fixa é o critério: "nada aconteceu" em 2 s.
sleep 2
foot=$(clients foot)
row "atalho editado: a tecla da base saiu" "Super+Return não abre outro em 2 s" "$foot janela(s)"
[ "$foot" = 1 ] || fail "com o terminal no Super+Y, o Super+Return ainda abriu o terminal ($foot janelas)"
keys_foot super+q 0 "atalho editado: Super+Q fecha"
set_config '{"shellShortcuts": {}}'
# no_edited: o atalho editado saiu do settings.lua.
no_edited() { ! grep -qF '"SUPER + y"' "$settings"; }
if ! wait_until 10 no_edited; then
    fail "o atalho editado (SUPER + y) não saiu do settings.lua em 10 s"
fi
super_y_unbound() { ! super_y_bound; }
wait_until 10 super_y_unbound || fail "o bind Super+Y continuou no hyprctl binds 10 s depois de o atalho voltar ao padrão"
keys_foot super+Return 1 "atalhos de volta: Super+Return"
keys_foot super+q 0 "atalhos de volta: Super+Q"

# Fase "config Lua": um erro no hyprland.lua do usuário vira aviso (conferido
# pela linha "Lucerna: erro em <caminho>" no session.log; a notificação do
# Hyprland só aparece na captura) e a sessão segue, com os atalhos.
phase "config Lua"
user_lua="$XDG_CONFIG_HOME/hypr/hyprland.lua"
mkdir -p "${user_lua%/*}"
printf 'error("erro de teste do hypr")\n' > "$user_lua"
timeout "$CMD_TIMEOUT" hyprctl reload > /dev/null || fail "o hyprctl reload falhou: $(why $?)"
if ! wait_until 5 grep -qF "Lucerna: erro em $user_lua" "$session_log"; then
    row "erro numa camada do usuário" "a linha no session.log em 5 s" "(não veio)"
    fail "depois do reload com o erro no $user_lua, a linha \"Lucerna: erro em\" não veio ao session.log em 5 s"
fi
row "erro numa camada do usuário" "a linha no session.log em 5 s" "Lucerna: erro em .../hypr/hyprland.lua"
shot_n config-lua
timeout "$CMD_TIMEOUT" hyprctl version > /dev/null || fail "o Hyprland parou de responder depois do erro na camada do usuário"
wait_until 5 shell_ready || fail "o shell parou de responder depois do erro na camada do usuário"
row "a sessão segue" "o Hyprland e o shell respondem" "sim"
keys_foot super+Return 1 "a sessão segue: Super+Return"
keys_foot super+q 0 "a sessão segue: Super+Q"
rm -f "$user_lua"
timeout "$CMD_TIMEOUT" hyprctl reload > /dev/null || fail "o hyprctl reload (sem o erro) falhou: $(why $?)"
wait_until 5 shell_ready || fail "o shell não respondeu depois do reload sem o erro"

# Fase "supervisor": as quedas do shell (o qs morto com KILL, pelo pid que o
# supervisor gravou). Uma queda volta sozinha com o aviso; a 4ª na janela
# leva ao modo de segurança (as pausas encurtadas pelo LUCERNA_CRASH_DELAYS);
# duas nele, à tela de emergência; o shell start volta ao normal. Com o shell
# parado, os atalhos que ele aplicou ficam no Hyprland, e o Ctrl+Alt+Delete
# abre a emergência.
# qs_gone <pid>: o processo saiu.
qs_gone() { ! kill -0 "$1" 2> /dev/null; }
# qs_back <pid antigo>: um qs novo gravado e o shell respondendo.
qs_back() {
    local p
    p=$(current_qs)
    [ -n "$p" ] && [ "$p" != "$1" ] && shell_ready
}
# kill_qs [volta]: KILL no qs do supervisor; com "volta", espera o novo (15 s).
kill_qs() {
    local old
    old=$(current_qs)
    [ -n "$old" ] || fail "não achei o pid do qs ($rt/qs.pid vazio)"
    copy_logs
    kill -KILL "$old" 2> /dev/null || fail "não consegui matar o qs ($old)"
    wait_until 5 qs_gone "$old" || fail "o qs ($old) não saiu em 5 s depois do KILL"
    if [ "${1:-}" = volta ]; then
        wait_until 15 qs_back "$old" || fail "o shell não voltou em 15 s depois da queda (shell status \"$(shell_status)\")"
    fi
}
# crash_noticed: o shell novo consumiu o crash.json (ele o apaga depois de
# avisar) e tem ao menos uma notificação. O critério forte é o crash.json
# consumido; a contagem não separa o aviso da queda de outra notificação.
crash_noticed() {
    noticed=$(ipc notifications count 2> /dev/null || true)
    [ "${noticed:-0}" -ge 1 ] 2> /dev/null && [ ! -e "$rt/crash.json" ]
}
# emergency_up: a tela de emergência viva (o pid dela com o qs -p).
emergency_up() {
    local p
    read -r p < "$rt/emergency.pid" 2> /dev/null || return 1
    [[ $(tr '\0' ' ' < "/proc/$p/cmdline" 2> /dev/null) == *"qs -p "*emergency* ]]
}
phase "supervisor"
kill_qs volta
wait_until 10 crash_noticed || true
row "queda simples" "volta sozinho com o aviso (notificação, crash.json apagado) em 10 s" "${noticed:-0} notificação(ões)"
crash_noticed || fail "o shell voltou, mas sem o aviso da queda em 10 s (${noticed:-0} notificações; crash.json $([ -e "$rt/crash.json" ] && echo ficou || echo saiu))"
kill_qs volta
kill_qs volta
kill_qs volta
wait_until 15 status_is "supervised safe" || true
row "4ª queda em 60 s" "supervised safe em 15 s" "${status:-(nada)}"
[ "$status" = "supervised safe" ] || fail "depois da 4ª queda, o shell status é \"$status\"; o esperado era o modo de segurança"
kill_qs volta
kill_qs
wait_until 15 status_is "supervised emergency" || true
wait_until 15 emergency_up || true
row "2 quedas no modo de segurança" "supervised emergency e a tela de emergência em 15 s" "${status:-(nada)}"
if [ "$status" != "supervised emergency" ] || ! emergency_up; then
    if emergency_up; then emergency="aberta"; else emergency="não abriu"; fi
    fail "depois de duas quedas no modo de segurança, o shell status é \"$status\" e a emergência $emergency"
fi
shot_n emergencia
emergency_pid=$(cat "$rt/emergency.pid")
lucerna-session shell start || fail "o lucerna-session shell start falhou"
wait_until 15 shell_up || true
row "shell start" "supervised running e respondendo em 15 s" "${status:-(nada)}"
shell_up || fail "depois do shell start, o shell não voltou ao normal em 15 s (\"$status\")"
wait_until 5 qs_gone "$emergency_pid" || fail "o shell voltou, mas a emergência ($emergency_pid) continuou aberta"
row "shell start" "a emergência fechada" "sim"
lucerna-session shell stop || fail "o lucerna-session shell stop falhou"
wait_until 10 status_is "supervised held" || true
row "shell stop" "supervised held em 10 s" "${status:-(nada)}"
[ "$status" = "supervised held" ] || fail "depois do shell stop, o shell status é \"$status\""
keys_foot super+Return 1 "shell parado: os atalhos ficam (Super+Return)"
keys_foot super+q 0 "shell parado: Super+Q"
vkey key ctrl+alt+Delete || fail "o teclado virtual não mandou ctrl+alt+Delete: $(why $?)"
power_emergency() {
    grep -qF "Ctrl+Alt+Delete: o shell não respondeu; a tela de emergência" "$session_log" && emergency_up
}
wait_until 10 power_emergency || true
row "Ctrl+Alt+Delete sem o shell" "a emergência de energia em 10 s" "$(power_emergency && echo aberta || echo '(não abriu)')"
power_emergency || fail "o Ctrl+Alt+Delete com o shell parado não abriu a tela de emergência em 10 s (veja session.log)"
shot_n ctrl-alt-del
emergency_pid=$(cat "$rt/emergency.pid")
kill -TERM "$emergency_pid" 2> /dev/null || true
wait_until 5 qs_gone "$emergency_pid" || fail "a emergência ($emergency_pid) não saiu com o TERM"
lucerna-session shell start || fail "o lucerna-session shell start falhou"
wait_until 15 shell_up || fail "depois do shell start, o shell não voltou em 15 s (\"$status\")"
row "shell start" "supervised running e respondendo em 15 s" "$status"

# Fase "bloqueio": o logind falso bloqueia e desbloqueia; no Suspend, a tela
# de bloqueio está de pé antes de o inibidor delay ser solto; o shell morto
# bloqueado volta bloqueado; com o shell parado, o `lucerna-session unlock`
# (o do TTY) esvazia a marca, e o shell volta desbloqueado.
# locked_is <true|false>: o session isLocked; o último fica em $locked.
locked_is() {
    locked=$(ipc session isLocked 2> /dev/null || true)
    [ "$locked" = "$1" ]
}
# check_locked <esperado> <passo> [segundos]
check_locked() {
    wait_until "${3:-5}" locked_is "$1" || true
    row "$2" "isLocked $1 em ${3:-5} s" "${locked:-(sem resposta)}"
    [ "$locked" = "$1" ] || fail "bloqueio: $2 — o session isLocked ficou em \"$locked\" (esperado $1)"
}
phase "bloqueio"
logind_call LockSession > /dev/null || fail "o org.lucerna.Test.LockSession falhou"
check_locked true "LockSession bloqueia"
# O LockedHint vem depois do isLocked: com a tela de bloqueio desenhada.
hint_on() {
    hint=$(logind_status 's["lockedHint"]' || true)
    [ "$hint" = true ]
}
wait_until 5 hint_on || true
row "LockSession bloqueia" "o LockedHint ligado em 5 s" "${hint:-(sem resposta)}"
[ "$hint" = true ] || fail "bloqueio: o shell bloqueou sem ligar o LockedHint (veio \"$hint\")"
shot_n bloqueio
logind_call UnlockSession > /dev/null || fail "o org.lucerna.Test.UnlockSession falhou"
check_locked false "UnlockSession desbloqueia"
held() { [ "$(logind_status 's["delayHeld"] > 0')" = true ]; }
wait_until 10 held || fail "bloqueio: o shell não segurou o inibidor delay em 10 s"
logind_call Suspend > /dev/null || fail "o org.lucerna.Test.Suspend falhou"
sleep_state=$(logind_status '[s["lastSleep"]["timedOut"], s["lastSleep"]["lockedHintAtSleep"]]') || true
row "Suspend" "[timedOut, LockedHint ao dormir] = [false, true]" "${sleep_state:-(sem resposta)}"
[ "$sleep_state" = "[false, true]" ] || fail "bloqueio: o Suspend devia soltar o inibidor antes do prazo com a tela bloqueada (veio \"$sleep_state\")"
check_locked true "Suspend bloqueia"
kill_qs volta
check_locked true "o shell reerguido volta bloqueado" 15
lucerna-session shell stop || fail "o lucerna-session shell stop falhou"
wait_until 10 status_is "supervised held" || fail "depois do shell stop, o shell status é \"$status\""
# Com o shell parado bloqueado, o Hyprland fica com a tela de bloqueio caída:
# os binds não agem. O efeito do unlock é conferido no próprio Hyprland (o
# código 0 e a marca vazia não bastam: o hyprctl eval pode sair 0 com um erro
# no Lua). Aqui a espera fixa é o critério de "nada aconteceu" em 2 s.
vkey key super+Return || fail "o teclado virtual não mandou super+Return: $(why $?)"
sleep 2
foot=$(clients foot)
row "tela de bloqueio caída" "Super+Return não abre o terminal em 2 s" "$foot janela(s)"
[ "$foot" = 0 ] || fail "com o shell parado bloqueado, o Super+Return abriu o terminal: o Hyprland não estava bloqueado"
code=0
timeout "$CMD_TIMEOUT" lucerna-session unlock || code=$?
row "unlock do TTY" "código 0 e a marca do bloqueio vazia" "código $code, marca: $(cat "$rt/locked" 2> /dev/null || true)"
[ "$code" = 0 ] || fail "o lucerna-session unlock saiu com código $code (veja session.log)"
[ ! -s "$rt/locked" ] || fail "depois do lucerna-session unlock com o shell parado, a marca $rt/locked continuou"
keys_foot super+Return 1 "unlock do TTY: o Hyprland solta a tela (Super+Return)"
keys_foot super+q 0 "unlock do TTY: Super+Q"
lucerna-session shell start || fail "o lucerna-session shell start falhou"
wait_until 15 shell_up || fail "depois do shell start, o shell não voltou em 15 s (\"$status\")"
check_locked false "o shell volta desbloqueado"
shot_n desbloqueado
# --- fim das fases ---

# O shell para antes (shell stop): saindo junto com o Hyprland, o qs avisaria
# que a conexão Wayland e o socket de eventos caíram, avisos esperados no fim
# da sessão que o logcheck não teria como separar de uma queda de verdade.
lucerna-session shell stop || fail "o lucerna-session shell stop (antes do logout) falhou"
wait_until 10 status_is "supervised held" || fail "antes do logout, o shell status ficou em \"$status\""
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
