#!/usr/bin/env bash
# Teste de fumaça: sobe o sway headless (o Hyprland não sobe sem GPU), um
# D-Bus de sessão, um PipeWire e um WirePlumber próprios (o som isolado, com o
# sink nulo de ci/audio/), um mpv tocando nele um arquivo de ruído com título e
# artista (o player MPRIS; o arquivo é gerado pelo ffmpeg), o servidor falso de
# letras e clima (ci/web-fake.py, em 127.0.0.1) e o lucernad (dev/lucernad.sh,
# compilado no ci/setup.sh, com o LUCERNAD_WEB_BASE apontando para o servidor
# falso: nada vai à internet), roda o shell
# instrumentado numa cópia do repositório (copy_repo, do ci/lib.sh), abre cada
# painel por IPC, confere o `panels get`, tira uma captura de cada estado e
# reprova com aviso ou erro fora do ci/tolerated.txt. Duas fases do lucernad:
# com ele, o shell precisa conectar ("lucerna: conectado ao lucernad" no log em
# 10 s); depois do último passo, ele é parado ("lucernad fora"), o shell precisa
# notar ("lucerna: sem conexão com o lucernad" em 10 s) e as abas Desempenho,
# Painel e Clima são abertas e capturadas de novo, com o "indisponível". Antes disso, a
# fase "espectro": com a aba Mídia aberta, o lucernad precisa capturar o mpv,
# as bandas precisam mexer, e com o painel fechado o fluxo de captura some.
# E a fase "área de transferência", antes do painel dela: o lucernad sobe sem
# WAYLAND_DISPLAY (a sessão chega pelo clipboard.configure do shell), e o
# lucernad-selecao (o exemplo do lucernad, no lugar do wl-clipboard) copia um
# texto, a primeira captura (image/png) e uma senha marcada; o histórico
# precisa trazer o texto (5 s) e a imagem com miniatura, e não a senha (1 s);
# a busca "fumaca" acha o texto com o trecho marcado, e o `lucernad copiar`
# põe o texto de volta na seleção (lido pelo lucernad-selecao). O painel da
# área de transferência é capturado com os dois itens.
# Depois dela, a fase "brilho": o lucernad sobe com LUCERNAD_POWER_ROOT numa
# árvore falsa (ci/power-root.sh: uma tela integrada de teste com 1000 de
# máximo e 500 de valor; nada de logind, DDC ou /sys de verdade); o `lucernad
# brilho` precisa mostrar a `backlight` em 50% (5 s), a tecla `brightness up`
# precisa levar o arquivo da árvore a 550 (2 s, com a captura do OSD) e dez
# teclas seguidas, a 1000 (2 s, a rajada juntada no limite); a central é
# capturada com o slider. Depois do brilho, a fase "modo jogo": o lucernad
# fala com um Hyprland falso (ci/hypr-fake.py, nos sockets de
# $XDG_RUNTIME_DIR/hypr/fumaca, pelo HYPRLAND_INSTANCE_SIGNATURE=fumaca só no
# ambiente dele: o shell no sway não o vê); o `lucernad jogo ligar` precisa
# deixar o desfoque, as sombras e as animações do falso desligados e o `ipc
# call game get` do shell começando com "ligado" (5 s, com a captura do aviso e
# do ícone na barra); o `lucernad jogo desligar`, as cinco opções iguais às do
# começo e o `game get` em "desligado" (5 s); e a lista "nunca" de fábrica do
# `ipc call game defaults` igual à do `game.defaults` do lucernad, pedida no
# socket (5 s). Depois do modo jogo, a fase "rede": a busca de cidade
# "Cacau" pelo IPC weather (o servidor falso responde três cidades) e a escolha
# da primeira, que precisa ser "Cacaulândia, Rondônia, BR" (5 s); com a aba
# Clima aberta, o web.weather do `lucernad --json status` precisa chegar a
# ready com 7 dias (5 s, com a captura); com a aba Mídia aberta, o web.lyrics
# precisa trazer a letra da faixa do mpv (found, lrclib, 4 linhas, em 5 s, com
# a captura); e o log do servidor falso precisa ter ao menos um pedido de cada
# fonte (LRCLIB, previsão, busca de cidade). Na fase "lucernad fora", a página
# Tela e ociosidade das configurações também é capturada, com o brilho
# "Indisponível", e a aba Clima, com o "Indisponível".
# Por último, a fase "logind": o shell roda desde o começo com o logind falso
# (ci/logind-fake.sh, num barramento privado na pasta temporária da fumaça;
# LUCERNA_LOGIND_BUS só no ambiente do shell, nunca o barramento do sistema).
# O shell precisa segurar o inibidor delay (10 s) e ter perguntado o
# CanHibernate (a opção de hibernar some sem swap), e com o "Hibernar" escolhido
# o `ipc call energy criticalAction` precisa trazer "suspend" (o falso responde
# "na": sem hibernação, o shell suspende); o org.lucerna.Test.Suspend
# precisa terminar com o inibidor solto antes do prazo (lastSleep.timedOut
# false), o LockedHint ligado na hora de dormir e o `session isLocked` em true
# (com a captura); ao acordar, o inibidor de novo (10 s); o UnlockSession
# desbloqueia e o LockSession bloqueia (5 s cada), e um UnlockSession no fim
# deixa a tela livre para o repouso.
# Antes do repouso, a fase "qs sem supervisor": um segundo qs com
# LUCERNA_SESSION=1 e sem a LUCERNA_SUPERVISED (o exec_cmd do qs no
# hyprland.lua da pessoa, dentro da sessão Lucerna) precisa sair sozinho em
# 10 s, com código 0 e a linha "este qs sai" no log dele, sem derrubar o shell
# da fumaça.
# Fluxos com o teclado virtual (ci/vkey.py) e o ponteiro virtual
# (ci/vclick.py), conferindo o efeito e não só o painel aberto: o lançador
# aberto, "fumaca" digitado e Enter rodam o app de teste (um .desktop na raiz
# de dados da fumaça que cria um arquivo) e fecham o lançador; com outra
# cópia por cima, o painel da área de transferência aberto, "fumaca" digitado
# e Enter põem o texto de volta na seleção; na central, o clique no tile Não
# perturbe (no centro que o `ipc call controls tileCenter dnd` devolve) liga a
# preferência no config.json, e o segundo a desliga.
# Antes da fase "lucernad fora", a fase "lucerna-hello": o app de exemplo do
# lucerna-sdk (compilado na revisão de dev/lucerna-sdk.rev, com o manifesto na
# raiz de apps da fumaça) roda junto do shell e do lucernad; o `lucerna-hello
# add 3` leva o contador a 3 e o `reset` o volta a 0 (5 s cada), conferidos
# pelo `lucerna-hello --json status`. O item na barra fica para quando o shell
# servir o shell.sock.
# O som nunca alcança um alto-falante: o PipeWire da fumaça é próprio, sem os
# monitores de hardware, e o mpv toca só no sink nulo. A unidade roda de novo
# numa cópia separada (unit_suites e unit_run, do ci/lib.sh), e a cobertura de
# todas as funções (unidade + fumaça) sai junto, sem bloquear.
#
# Reprova com: função fora do padrão na instrumentação --all (arquivo:linha),
# sway, D-Bus, som isolado (sem o sink nulo em 10 s), mpv (sem o nome MPRIS em
# 10 s), lucernad ou shell que não sobe (sem "Configuration Loaded" no log),
# shell que não conecta ao lucernad ou não nota a saída dele, o lucernad que não
# captura o mpv com a aba Mídia aberta (10 s), bandas paradas (nenhum quadro
# com valor acima de 0,05 em 5 s), fluxo de captura que sobra com o painel
# fechado (5 s), a área de transferência (texto que não entra em 5 s, imagem
# sem miniatura, senha que entra, busca sem o texto ou sem o trecho, colar de
# volta que não devolve o texto), o brilho (lucernad sem o aviso da árvore de
# teste no log, a tela falsa que não aparece em 50% em 5 s, a tecla que não
# leva o arquivo a 550 ou a rajada que não chega a 1000, cada uma em 2 s), o
# modo jogo (o Hyprland falso sem socket em 10 s, os efeitos que não desligam
# ou não voltam ao estado do começo, o `game get` que não acompanha, ou a lista
# "nunca" de fábrica do shell diferente da do `game.defaults`, cada um em 5 s),
# a rede
# (o servidor falso que não grava o porto em 10 s, o lucernad sem o aviso "a rede é
# de teste" no log, a cidade escolhida diferente de "Cacaulândia, Rondônia, BR",
# a previsão que não chega a ready com 7 dias, a letra que não chega a found da
# lrclib com 4 linhas, cada uma em 5 s, ou o log do servidor falso sem um pedido
# de cada fonte), o logind (o falso que não sobe, o inibidor que o shell não
# segura ou não pega de novo ao acordar, o Suspend que espera o prazo ou dorme
# sem o LockedHint, a sessão que não bloqueia ao dormir, o Unlock e o Lock que
# o shell não segue), `ipc call`
# com código diferente de 0, `panels get` diferente do esperado, painel que não
# fecha, shell que cai (inclusive no repouso de 5 s depois do último passo),
# o qs sem supervisor na sessão Lucerna que não sai em 10 s com a linha no log,
# os fluxos pelo teclado e pelo mouse (o lançador que não abre, o app de teste
# que não roda ou o lançador que não fecha; a busca do painel da área de
# transferência que não escolhe o texto ou o Enter que não o põe na seleção;
# o tile Não perturbe que não para à mostra ou o clique que não muda o
# doNotDisturb, cada um em 5 s), o lucerna-hello (o add ou o reset que
# falham ou não levam o contador a 3 e a 0 em 5 s, o lucernad que para de
# responder com ele rodando),
# shell que não encerra limpo com `qs kill` (código 0 em 10 s), aviso ou erro
# fora do ci/tolerated.txt no log final (conferido depois do encerramento), a
# unidade da cópia separada que falha e todo `ipc call` ou grim que passa de
# 10 s (timeout, com o fim do shell.log na saída).
#
# Só encerra os próprios processos (os grupos do shell, dos lucernad-selecao,
# do serviço do lucerna-hello (achado pelo XDG_RUNTIME_DIR da fumaça),
# do mpv, do lucernad, dos servidores falsos, do WirePlumber, do PipeWire, do D-Bus e
# do sway, por PID), nunca por nome:
# rodada fora do container, não derruba a sessão do usuário.
#
# O que a fumaça não confere por IPC: a aba do painel superior, a página da
# central e o tópico das configurações que ficaram abertos. Os IPCs dashboard,
# central e settings não devolvem o estado atual; uma aba, página ou tópico
# que não abre só aparece como erro no log (o logcheck) e na captura.
#
# Saída em $CI_OUT: shell.log, sway.log, dbus.log, pipewire.log,
# wireplumber.log, mpv.log, web-fake.log, hypr-fake.log, lucernad.log,
# kill.log, logind-fake.log, hello.log, unit-smoke.log, shots/NN-<passo>.png, coverage.md e summary.md (tabela passo, esperado, veio).
set -euo pipefail

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=ci/lib.sh
. "$repo/ci/lib.sh"
# shellcheck source=ci/steps.sh
. "$repo/ci/steps.sh"
# Todo `ipc call`, captura e tecla tem timeout (as funções do ci/steps.sh): sem
# ele, um shell travado deixaria o job parado até o limite do workflow, sem
# diagnóstico.
CMD_TIMEOUT=10

out=${CI_OUT:-$repo/ci-out}
mkdir -p "$out/shots"
out=$(cd "$out" && pwd)
work=$(mktemp -d)
# O sway, o D-Bus, o PipeWire, o WirePlumber, o mpv, o servidor falso, o
# lucernad e o shell
# rodam cada um no próprio grupo de processos (setsid), e só esses grupos são
# encerrados: nada é morto por nome, para a fumaça rodada fora do container
# nunca derrubar o shell, o sway ou o som de verdade do usuário.
sway_pid=""
dbus_pid=""
pipewire_pid=""
wireplumber_pid=""
mpv_pid=""
lucernad_pid=""
web_pid=""
hypr_pid=""
logind_dir=""
selecao_pids=()
qs_pid=""
shell_pid=""
logs_checked=0
# clean_log: o log do shell (a saída crua do qs) sem cores, em $CI_OUT.
clean_log() {
    if [ -f "$work/raw.log" ]; then
        sed 's/\x1b\[[0-9;]*m//g' "$work/raw.log" > "$out/shell.log"
    fi
}
# hello_pids: os PIDs do `lucerna-hello serve` deste usuário cujo ambiente
# tem o XDG_RUNTIME_DIR da fumaça ($work/run, escrito por extenso: o cleanup
# roda também antes do export, e nunca pode pegar o serviço de verdade do
# usuário pelo XDG_RUNTIME_DIR herdado), lido em /proc/<pid>/environ.
hello_pids() {
    local dir args
    for dir in /proc/[0-9]*; do
        [ -O "$dir" ] || continue
        mapfile -d '' -t args < "$dir/cmdline" 2> /dev/null || continue
        [ "${#args[@]}" = 2 ] && [ "${args[0]##*/}" = lucerna-hello ] && [ "${args[1]}" = serve ] || continue
        tr '\0' '\n' < "$dir/environ" 2> /dev/null | grep -qxF "XDG_RUNTIME_DIR=$work/run" && echo "${dir#/proc/}"
    done
    return 0
}
# shellcheck disable=SC2329 # chamada pelo trap
cleanup() {
    stop_group "$qs_pid"
    local pid
    for pid in "${selecao_pids[@]}"; do
        stop_group "$pid"
    done
    stop_group "$mpv_pid"
    # O serviço do lucerna-hello sobe pela CLI, fora dos grupos da fumaça
    # (num grupo próprio): encerrado pelo PID, só o `lucerna-hello serve`
    # deste usuário com o XDG_RUNTIME_DIR da fumaça, nunca por nome solto.
    for pid in $(hello_pids); do
        stop_group "$pid"
    done
    cp "$work/state/lucerna/hello/serve.log" "$out/hello.log" 2> /dev/null || true
    stop_group "$lucernad_pid"
    stop_group "$web_pid"
    stop_group "$hypr_pid"
    if [ -n "$logind_dir" ]; then
        bash "$repo/ci/logind-fake.sh" stop "$logind_dir" || true
        cp "$logind_dir/lucerna-fake-logind.log" "$out/logind-fake.log" 2> /dev/null || true
    fi
    stop_group "$wireplumber_pid"
    stop_group "$pipewire_pid"
    stop_group "$dbus_pid"
    stop_group "$sway_pid"
    # O que o shell escreveu até o fim (inclusive depois de uma falha) vai para
    # o artefato.
    clean_log || true
    rm -rf "$work"
}
trap cleanup EXIT

summary_init "Fumaça"

# on_fail (chamada pelo fail do ci/steps.sh): antes da conferência final do
# log, mostra também os avisos e erros do log até aqui que o ci/tolerated.txt
# não cobre (a causa de um painel que não abriu costuma estar lá).
# shellcheck disable=SC2329 # chamada pelo fail
on_fail() {
    if [ "$logs_checked" = 0 ] && [ -f "$work/raw.log" ]; then
        clean_log
        echo "--- avisos e erros do log até aqui, fora do ci/tolerated.txt ---" >&2
        python3 "$repo/ci/logcheck.py" "$repo/ci/tolerated.txt" "$out/shell.log" "$out/sway.log" >&2 || true
        # O fim do log é o trecho de um travamento (o que o shell fazia quando parou).
        echo "--- últimas linhas do shell.log ---" >&2
        tail -n 15 "$out/shell.log" >&2 2> /dev/null || true
    fi
}

export XDG_RUNTIME_DIR="$work/run" XDG_CONFIG_HOME="$work/config" XDG_STATE_HOME="$work/state" XDG_CACHE_HOME="$work/cache" XDG_DATA_HOME="$work/data"
install -d -m 700 "$XDG_RUNTIME_DIR"
# O app de teste do fluxo do lançador: um .desktop na raiz de dados da fumaça
# que só cria $work/app-rodou (o caminho vai por extenso: o Exec não expande
# variáveis). O shell lê os .desktop ao subir.
mkdir -p "$XDG_DATA_HOME/applications"
printf '%s\n' '[Desktop Entry]' 'Type=Application' 'Name=Teste da Fumaça' "Exec=touch $work/app-rodou" \
    > "$XDG_DATA_HOME/applications/lucerna-teste-fumaca.desktop"
cfg="$XDG_CONFIG_HOME/quickshell/lucerna"
copy_repo "$cfg" || fail "não consegui copiar o repositório para a pasta de configuração do shell"
# Com --all, toda função de todos os .qml precisa estar no padrão
# `function nome(...) {` numa linha: o coverage.py lista cada uma fora dele como
# "arquivo:linha: função fora do padrão" e sai com 1. Nada é pulado.
python3 "$repo/ci/coverage.py" instrument "$cfg" --all \
    || fail "a instrumentação (--all) achou função fora do padrão \"function nome(...) {\" numa linha (arquivo:linha acima): ponha a declaração inteira numa linha no .qml"

# sway headless com uma saída de 1920x1080. Sem o Xwayland e sem o swaybg (o
# fundo é do próprio shell): o container não tem nenhum dos dois, e o sway
# registraria um ERROR para cada um. O socket é o primeiro wayland-* que ele
# abrir (o nome muda com o que já existe no XDG_RUNTIME_DIR), detectado, não
# fixo.
printf '%s\n' 'output HEADLESS-1 resolution 1920x1080' 'xwayland disable' 'swaybg_command -' > "$work/sway.cfg"
# Num script, o filho em segundo plano não lidera grupo: o setsid cria a sessão
# sem outro fork, e o PID do sway é o do grupo.
WLR_BACKENDS=headless WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1 \
    setsid sway -c "$work/sway.cfg" > "$out/sway.log" 2>&1 &
sway_pid=$!
socket=""
for _ in $(seq 100); do
    socket=$(find "$XDG_RUNTIME_DIR" -maxdepth 1 -type s -name 'wayland-*' -printf '%f\n' | sort | head -n 1)
    [ -n "$socket" ] && break
    kill -0 "$sway_pid" 2> /dev/null || break
    sleep 0.2
done
[ -n "$socket" ] || fail "o sway não abriu nenhum socket wayland-* em $XDG_RUNTIME_DIR em 20 s (veja sway.log)"
row "sway headless" "um socket wayland-*" "$socket"
export WAYLAND_DISPLAY=$socket QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software

# O D-Bus de sessão, o PipeWire e o WirePlumber da fumaça, todos no
# XDG_RUNTIME_DIR dela: o lucernad, o mpv e o shell usam o mesmo barramento
# (o daemon acha o player pelo nome MPRIS) e o mesmo PipeWire. Nunca os do
# host: o PIPEWIRE_REMOTE herdado sai, e o PipeWire próprio não tem os
# monitores de hardware (o wireplumber.conf de ci/audio/), só o sink nulo.
unset PIPEWIRE_REMOTE
export PIPEWIRE_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus
setsid dbus-daemon --session --nofork --nopidfile --address="$DBUS_SESSION_BUS_ADDRESS" > "$out/dbus.log" 2>&1 &
dbus_pid=$!
for _ in $(seq 50); do
    [ -S "$XDG_RUNTIME_DIR/bus" ] && break
    kill -0 "$dbus_pid" 2> /dev/null || break
    sleep 0.2
done
if [ ! -S "$XDG_RUNTIME_DIR/bus" ]; then
    row "D-Bus de sessão" "socket em 10 s" "(não veio)"
    fail "o dbus-daemon não abriu $XDG_RUNTIME_DIR/bus em 10 s (veja dbus.log)"
fi
row "D-Bus de sessão" "socket em 10 s" "bus"

install -D -m 644 "$repo/ci/audio/pipewire.conf" "$XDG_CONFIG_HOME/pipewire/pipewire.conf.d/pipewire.conf"
install -D -m 644 "$repo/ci/audio/wireplumber.conf" "$XDG_CONFIG_HOME/wireplumber/wireplumber.conf.d/wireplumber.conf"
setsid pipewire > "$out/pipewire.log" 2>&1 &
pipewire_pid=$!
setsid wireplumber > "$out/wireplumber.log" 2>&1 &
wireplumber_pid=$!
sink=0
for _ in $(seq 50); do
    if wpctl status 2> /dev/null | grep -q lucerna-nulo; then
        sink=1
        break
    fi
    sleep 0.2
done
if [ "$sink" = 0 ]; then
    row "som isolado" "sink nulo em 10 s" "(não veio)"
    fail "o sink lucerna-nulo não apareceu no wpctl status em 10 s (veja pipewire.log e wireplumber.log)"
fi
row "som isolado" "sink nulo em 10 s" "lucerna-nulo"

# O player: o mpv tocando sem fim 20 s de ruído rosa com título e artista (a
# faixa que o servidor falso conhece: o lucernad não busca letra de faixa sem
# artista), só no sink nulo, com o MPRIS do mpv-mpris no barramento da fumaça.
# O nome leva o sufixo da instância (org.mpris.MediaPlayer2.mpv.instance-<id>,
# do mpv-mpris novo): a fumaça guarda o nome que veio.
ffmpeg -loglevel error -f lavfi -i anoisesrc=color=pink:amplitude=0.5 -t 20 \
    -metadata title="Canção da Fumaça" -metadata artist="Lucerna" "$work/fumaca.ogg" \
    || fail "o ffmpeg não gerou o arquivo de ruído com as etiquetas ($work/fumaca.ogg)"
setsid mpv --no-video --vo=null --no-terminal --ao=pipewire --audio-device=pipewire/lucerna-nulo \
    --loop-file=inf "$work/fumaca.ogg" > "$out/mpv.log" 2>&1 &
mpv_pid=$!
mpris=""
for _ in $(seq 50); do
    mpris=$(dbus-send --session --print-reply --dest=org.freedesktop.DBus / org.freedesktop.DBus.ListNames 2> /dev/null \
        | grep -oE '"org\.mpris\.MediaPlayer2\.mpv(\.[^"]*)?"' | tr -d '"' | head -n 1 || true)
    [ -n "$mpris" ] && break
    kill -0 "$mpv_pid" 2> /dev/null || break
    sleep 0.2
done
if [ -z "$mpris" ]; then
    row "player de teste" "org.mpris.MediaPlayer2.mpv* em 10 s" "(não veio)"
    fail "o mpv não registrou um nome org.mpris.MediaPlayer2.mpv* em 10 s (veja mpv.log)"
fi
row "player de teste" "org.mpris.MediaPlayer2.mpv* em 10 s" "$mpris"

# O lucernad no próprio grupo, como o sway, com a ociosidade em 10 min (a
# fumaça inteira cabe nela); o socket dele fica no XDG_RUNTIME_DIR da fumaça.
# Sem WAYLAND_DISPLAY: a área de transferência observa a sessão que o shell
# manda no clipboard.configure (o caminho do daemon sem sessão no ambiente).
# O brilho é o de uma árvore falsa (LUCERNAD_POWER_ROOT, criada pelo
# ci/power-root.sh): a fumaça rodada fora do container nunca toca o brilho de
# verdade. O barramento do sistema do lucernad aponta para um socket que não
# existe (DBUS_SYSTEM_BUS_ADDRESS): rodada no host, a fase "modo jogo" não
# segura o perfil de energia de verdade.
# O servidor falso de letras e clima (ci/web-fake.py), no próprio grupo: grava
# o porto livre que pegou em 127.0.0.1, e o lucernad vai a ele pelo
# LUCERNAD_WEB_BASE (nunca às fontes de verdade).
setsid python3 -I "$repo/ci/web-fake.py" "$work/web-porto" > "$out/web-fake.log" 2>&1 &
web_pid=$!
for _ in $(seq 50); do
    [ -s "$work/web-porto" ] && break
    kill -0 "$web_pid" 2> /dev/null || break
    sleep 0.2
done
if [ ! -s "$work/web-porto" ]; then
    row "servidor falso de letras e clima" "porto em 10 s" "(não veio)"
    fail "o ci/web-fake.py não gravou o porto em 10 s (veja web-fake.log)"
fi
web_base="http://127.0.0.1:$(cat "$work/web-porto")"
row "servidor falso de letras e clima" "porto em 10 s" "$web_base"

# O Hyprland falso do modo jogo (ci/hypr-fake.py), no próprio grupo: os
# sockets da instância "fumaca" no XDG_RUNTIME_DIR da fumaça. Só o lucernad o
# vê (o HYPRLAND_INSTANCE_SIGNATURE vai só no ambiente dele).
setsid python3 -I "$repo/ci/hypr-fake.py" "$XDG_RUNTIME_DIR" > "$out/hypr-fake.log" 2>&1 &
hypr_pid=$!
hypr_state="$XDG_RUNTIME_DIR/hypr/fumaca/estado.json"
for _ in $(seq 50); do
    [ -S "$XDG_RUNTIME_DIR/hypr/fumaca/.socket.sock" ] && [ -s "$hypr_state" ] && break
    kill -0 "$hypr_pid" 2> /dev/null || break
    sleep 0.2
done
if [ ! -S "$XDG_RUNTIME_DIR/hypr/fumaca/.socket.sock" ]; then
    row "Hyprland falso" "socket em 10 s" "(não veio)"
    fail "o ci/hypr-fake.py não abriu o socket em 10 s (veja hypr-fake.log)"
fi
row "Hyprland falso" "socket em 10 s" "hypr/fumaca/.socket.sock"
hypr_before=$(cat "$hypr_state")

lucernad_sock="$XDG_RUNTIME_DIR/lucerna/lucernad.sock"
power_root="$XDG_RUNTIME_DIR/power"
bash "$repo/ci/power-root.sh" "$power_root" || fail "o ci/power-root.sh não criou a árvore falsa do brilho em $power_root"
power_file="$power_root/sys/class/backlight/lucerna_teste/brightness"
HYPRLAND_INSTANCE_SIGNATURE=fumaca DBUS_SYSTEM_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/sem-sistema LUCERNAD_WEB_BASE=$web_base LUCERNAD_POWER_ROOT=$power_root LUCERNA_IDLE_TIMEOUT_MS=600000 setsid env -u WAYLAND_DISPLAY lucernad serve > "$out/lucernad.log" 2>&1 &
lucernad_pid=$!
for _ in $(seq 50); do
    [ -S "$lucernad_sock" ] && break
    kill -0 "$lucernad_pid" 2> /dev/null || break
    sleep 0.2
done
if [ ! -S "$lucernad_sock" ]; then
    row "lucernad" "socket em 10 s" "(não veio)"
    fail "o lucernad não abriu $lucernad_sock em 10 s (veja lucernad.log)"
fi
row "lucernad" "socket em 10 s" "lucerna/lucernad.sock"
grep -qF "LUCERNAD_POWER_ROOT=$power_root: o brilho é de teste" "$out/lucernad.log" \
    || fail "o lucernad não avisou que o brilho é o da árvore de teste ($power_root; veja lucernad.log)"
row "lucernad" "brilho da árvore de teste" "LUCERNAD_POWER_ROOT=power"
grep -qF "LUCERNAD_WEB_BASE=$web_base: a rede é de teste" "$out/lucernad.log" \
    || fail "o lucernad não avisou que a rede é de teste ($web_base; veja lucernad.log)"
row "lucernad" "rede de teste" "LUCERNAD_WEB_BASE=$web_base"

# O logind falso (ci/logind-fake.sh) num barramento privado, antes do shell:
# o shell o escuta pelo LUCERNA_LOGIND_BUS e segura o inibidor nele. Nunca o
# barramento do sistema (rodada no host, seria o logind de verdade).
logind_dir="$work/logind"
logind_bus=$(bash "$repo/ci/logind-fake.sh" start "$logind_dir") \
    || fail "o logind falso não subiu (veja $logind_dir/lucerna-fake-logind.log)"
row "logind falso" "o nome org.freedesktop.login1 em 10 s" "barramento privado"

# O shell grava o próprio PID (o bash do meio dá lugar ao qs com exec, e o
# grupo é o dele): é por ele que a fumaça confere que o shell continua vivo e o
# encerra no fim.
# shellcheck disable=SC2016 # o $$ e o $1 expandem no bash de dentro
LUCERNA_LOGIND_BUS=$logind_bus setsid bash -c 'echo "$$" > "$1" && exec qs -c lucerna' _ "$work/qs.pid" > "$work/raw.log" 2>&1 &
qs_pid=$!
for _ in $(seq 120); do
    [ -z "$shell_pid" ] && [ -s "$work/qs.pid" ] && shell_pid=$(cat "$work/qs.pid")
    grep -q "Configuration Loaded" "$work/raw.log" && break
    kill -0 "$qs_pid" 2> /dev/null || break
    sleep 0.5
done
[ -n "$shell_pid" ] || shell_pid=$(cat "$work/qs.pid" 2> /dev/null || true)
clean_log
if ! grep -q "Configuration Loaded" "$out/shell.log"; then
    row "shell carregado" "Configuration Loaded" "(não veio)"
    fail "o shell não carregou (sem \"Configuration Loaded\" no log: o qs saiu antes ou passaram 60 s; veja shell.log)"
fi
row "shell carregado" "Configuration Loaded" "Configuration Loaded"

# wait_log <texto>: espera até 10 s pela linha no log cru do shell.
wait_log() {
    for _ in $(seq 50); do
        grep -qF "$1" "$work/raw.log" && return 0
        sleep 0.2
    done
    return 1
}
if ! wait_log "lucerna: conectado ao lucernad"; then
    row "shell conectado ao lucernad" "em 10 s" "(não conectou)"
    fail "o shell não conectou ao lucernad em 10 s"
fi
row "shell conectado ao lucernad" "em 10 s" "lucerna: conectado ao lucernad"

[ -n "$shell_pid" ] || fail "não achei o PID do shell ($work/qs.pid vazio)"

# alive: o shell (o próprio qs) está rodando.
alive() { kill -0 "$shell_pid" 2> /dev/null; }
n=0
shot "$out/shots/00-inicio.png" || fail "o grim não capturou a tela inicial: $(why $?)"

# step <esperado no panels get> <alvo> <função> [argumentos...]: chama o IPC,
# confere que o shell continua vivo e que o `panels get` traz o painel
# esperado, tira a captura e fecha tudo (panels close), conferindo que o
# `panels get` volta vazio.
step() {
    local expected=$1 name got
    shift
    n=$((n + 1))
    name=$(printf '%02d-%s' "$n" "$(printf '%s-' "$@" | tr -cd 'a-z0-9-' | sed 's/-*$//')")
    ipc "$@" > /dev/null || fail "ipc call $* falhou: $(why $?)"
    sleep 1
    alive || fail "o shell caiu depois de: ipc call $*"
    got=$(ipc panels get) || fail "ipc call panels get falhou: $(why $?)"
    row "ipc call $*" "$expected" "${got:-(nenhum)}"
    [ "$got" = "$expected" ] || fail "depois de \"ipc call $*\", o panels get trouxe \"$got\"; o esperado era \"$expected\""
    shot "$out/shots/$name.png" || fail "o grim não capturou $name: $(why $?)"
    ipc panels close > /dev/null || fail "ipc call panels close falhou: $(why $?)"
    got=$(ipc panels get) || fail "ipc call panels get falhou: $(why $?)"
    [ -z "$got" ] || fail "depois de \"ipc call panels close\" (passo $name), o panels get trouxe \"$got\"; o esperado era nenhum painel"
}

step launcher panels open launcher
# Nome que já foi painel (a barra lateral saiu): o IPC ignora e nada abre.
step "" panels open sidebar
step launcher launcher open files ""

# Fluxo do lançador pelo teclado: abrir, digitar o nome do app de teste,
# Enter; o app precisa rodar (o $work/app-rodou) e o lançador, fechar. O
# teclado virtual (ci/vkey.py) só digita depois de o panels get confirmar o
# lançador aberto: o foco do teclado vem com ele.
# panel_is <nome>: o panels get é o nome ("" = nenhum); o último fica em $got.
panel_is() {
    got=$(ipc panels get) || fail "ipc call panels get falhou: $(why $?)"
    [ "$got" = "$1" ]
}
n=$((n + 1))
ipc panels open launcher > /dev/null || fail "ipc call panels open launcher falhou: $(why $?)"
if ! wait_until 5 panel_is launcher; then
    row "lançador pelo teclado" "aberto em 5 s" "${got:-(nenhum)}"
    fail "o lançador não abriu em 5 s (o panels get trouxe \"$got\")"
fi
vkey type fumaca || fail "o teclado virtual não digitou \"fumaca\" no lançador: $(why $?)"
shot "$out/shots/$(printf '%02d' "$n")-lancador-teclado.png" || fail "o grim não capturou o lançador com a busca: $(why $?)"
vkey key Return || fail "o teclado virtual não mandou o Enter no lançador: $(why $?)"
if wait_until 5 test -e "$work/app-rodou"; then
    row "lançador pelo teclado" "o app de teste rodou em 5 s" "app-rodou"
else
    row "lançador pelo teclado" "o app de teste rodou em 5 s" "(não rodou)"
    fail "o app de teste não rodou em 5 s depois de digitar \"fumaca\" e Enter (veja a captura $(printf '%02d' "$n")-lancador-teclado.png: o texto chegou ao campo?)"
fi
wait_until 5 panel_is "" || true
row "lançador pelo teclado" "fechado depois do Enter" "${got:-(nenhum)}"
[ -z "$got" ] || fail "o lançador continuou aberto depois do Enter (o panels get trouxe \"$got\")"
alive || fail "o shell caiu no fluxo do lançador pelo teclado"

for tab in overview media performance weather; do
    step dashboard dashboard open "$tab"
done

# Fase "desfoque": o nível pelo IPC (blur get/set). Valor desconhecido não
# muda nada. Um painel aberto em cada nível, com captura (no sway não há
# desfoque; confere que trocar de nível não derruba o shell).
# blur_check <esperado no get> [set <nível>]: troca (se pedido), confere o get.
blur_check() {
    local expected=$1 got
    shift
    if [ $# -gt 0 ]; then
        ipc blur set "$1" > /dev/null || fail "ipc call blur set $1 falhou: $(why $?)"
    fi
    alive || fail "o shell caiu depois de: ipc call blur set ${1:-}"
    got=$(ipc blur get) || fail "ipc call blur get falhou: $(why $?)"
    row "ipc call blur ${1:+set $1 + }get" "$expected" "${got:-(nada)}"
    [ "$got" = "$expected" ] || fail "o blur get trouxe \"$got\"; o esperado era \"$expected\""
}
blur_check performance
blur_check full full
blur_check full xray
step dashboard dashboard open overview
blur_check off off
step dashboard dashboard open overview
blur_check performance performance
step dashboard dashboard open overview

# Fase "espectro": com a aba Mídia aberta, o shell assina as bandas e diz ao
# lucernad qual player seguir; o daemon liga um fluxo de captura ao nó do mpv.
# capture_state: o `capturing` e o `player` do spectrum.status numa linha
# ("true \"<nome>\""), de uma leitura só do `lucernad --json status` (vazio
# se o daemon não responder).
capture_state() {
    timeout "$CMD_TIMEOUT" lucernad --json status 2> /dev/null | python3 -c '
import json, sys
for line in sys.stdin:
    try:
        state = json.loads(line)
    except ValueError:
        continue
    status = state.get("spectrum.status") if isinstance(state, dict) else None
    if isinstance(status, dict):
        print(json.dumps(status.get("capturing")), json.dumps(status.get("player")))
        break
' || true
}
n=$((n + 1))
ipc dashboard open media > /dev/null || fail "ipc call dashboard open media falhou: $(why $?)"
state=""
for _ in $(seq 20); do
    state=$(capture_state)
    [ "$state" = "true \"$mpris\"" ] && break
    sleep 0.5
done
row "espectro" "capturando o mpv em 10 s" "${state:-(sem resposta)}"
[ "$state" = "true \"$mpris\"" ] \
    || fail "com a aba Mídia aberta, o spectrum.status não chegou a capturing true e player \"$mpris\" em 10 s (veio \"$state\"; veja lucernad.log)"
peak=$(timeout 5 lucernad --json watch spectrum.bands 2> /dev/null | python3 -c '
import json, sys
peak = 0.0
for line in sys.stdin:
    try:
        state = json.loads(line)
    except ValueError:
        continue
    data = state.get("data") if isinstance(state, dict) else None
    bands = data.get("bands") if isinstance(data, dict) else None
    if isinstance(bands, list) and bands:
        peak = max(peak, max(bands))
print(f"{peak:.3f}")
') || true
row "espectro" "bandas mexendo (máximo > 0,05 em 5 s)" "${peak:-(sem quadro)}"
python3 -c 'import sys; sys.exit(0 if float(sys.argv[1] or 0) > 0.05 else 1)' "${peak:-0}" \
    || fail "as bandas do spectrum.bands não passaram de 0,05 em 5 s (máximo ${peak:-nenhum}; veja lucernad.log e mpv.log)"
alive || fail "o shell caiu na fase do espectro"
shot "$out/shots/$(printf '%02d' "$n")-espectro-media.png" || fail "o grim não capturou o espectro: $(why $?)"
ipc panels close > /dev/null || fail "ipc call panels close falhou: $(why $?)"
# O pw-cli precisa responder (código 0): um PipeWire caído não passa por
# "sem fluxo".
nodes=""
for _ in $(seq 10); do
    state=$(capture_state)
    if graph=$(timeout "$CMD_TIMEOUT" pw-cli ls Node 2> /dev/null); then
        nodes=$(grep -c lucernad-espectro <<< "$graph" || true)
    else
        nodes="(pw-cli falhou)"
    fi
    [ "${state%% *}" = false ] && [ "$nodes" = 0 ] && break
    sleep 0.5
done
row "espectro" "sem fluxo com o anel fechado (5 s)" "capturing ${state%% *}, nós $nodes"
[ "${state%% *}" = false ] && [ "$nodes" = 0 ] \
    || fail "com o painel fechado, o espectro não parou em 5 s (capturing ${state%% *}, $nodes nó(s) lucernad-espectro no pw-cli)"
# Cada entrada abre a página do recurso (Wi-Fi, Bluetooth, saída de áudio,
# bateria, microfone); sem o recurso, como no CI, o estado inicial.
for entry in "" rede bluetooth som energia microfone notificacoes; do
    step central central open "$entry"
done
# Cada um dos dois painéis da central sozinho e os dois juntos: todos ficam
# no painel modal central.
step central central toggle som
step central central toggle ""
step central controls open rede
step central controls toggle ""
step central notifications open
step central notifications toggle
step central panels open central
step central panels toggle central
# O bloco Não perturbe da central pelo mouse: o clique no tile liga a
# preferência (o doNotDisturb do config.json) e o segundo a desliga. O ponto
# do clique vem do próprio shell (ipc call controls tileCenter dnd: o centro
# do tile desenhado), nunca de um ponto fixo da tela; o painel entra numa
# mola, então o ponto vale depois de duas leituras iguais seguidas.
# tile_settled <id>: o centro do tile, igual em duas leituras com 0,2 s entre
# elas; o último fica em $center.
tile_settled() {
    local before
    before=$(ipc controls tileCenter "$1") || fail "ipc call controls tileCenter $1 falhou: $(why $?)"
    sleep 0.2
    center=$(ipc controls tileCenter "$1") || fail "ipc call controls tileCenter $1 falhou: $(why $?)"
    [ -n "$center" ] && [ "$center" = "$before" ]
}
# dnd_is <valor>: o doNotDisturb do config.json; o último fica em $dnd.
dnd_is() {
    dnd=$(config_value doNotDisturb)
    [ "$dnd" = "$1" ]
}
# click_dnd <valor esperado depois do clique>
click_dnd() {
    local x y
    wait_until 5 tile_settled dnd || fail "o tile Não perturbe não ficou parado à mostra em 5 s (ipc call controls tileCenter dnd trouxe \"$center\")"
    read -r x y <<< "$center"
    timeout "$CMD_TIMEOUT" python3 -I "$repo/ci/vclick.py" "$x" "$y" || fail "o clique no Não perturbe ($x, $y) falhou: $(why $?)"
    wait_until 5 dnd_is "$1" || true
    row "central: clique no Não perturbe ($x, $y)" "doNotDisturb $1 em 5 s" "$dnd"
    [ "$dnd" = "$1" ] || fail "o doNotDisturb não mudou para $1 em 5 s depois do clique no tile Não perturbe em ($x, $y) (veio $dnd)"
}
ipc central open "" > /dev/null || fail "ipc call central open falhou: $(why $?)"
wait_until 5 panel_is central || fail "a central não abriu em 5 s (o panels get trouxe \"$got\")"
dnd=$(config_value doNotDisturb)
row "central: estado inicial" "doNotDisturb não true" "$dnd"
[ "$dnd" != true ] || fail "o doNotDisturb já começou ligado"
click_dnd true
n=$((n + 1))
shot "$out/shots/$(printf '%02d' "$n")-central-dnd.png" || fail "o grim não capturou a central com o Não perturbe: $(why $?)"
click_dnd false
alive || fail "o shell caiu no clique no Não perturbe"
ipc panels close > /dev/null || fail "ipc call panels close falhou: $(why $?)"
wait_until 5 panel_is "" || fail "a central não fechou em 5 s (o panels get trouxe \"$got\")"
# A barra fundida à moldura continua clicável por cima da central: um clique
# na hora (no meio do topo) com a central aberta troca a central pelo painel
# superior (o clique não cai na central, que fecharia tudo). Aberto, o painel
# superior é a própria barra transformada: outro clique no mesmo ponto cai
# nele, e ele fica aberto. O clique vem de um ponteiro virtual.
# click_pill <esperado no panels get>
click_pill() {
    local got
    n=$((n + 1))
    timeout "$CMD_TIMEOUT" python3 -I "$repo/ci/vclick.py" 960 21 || fail "o clique na pílula falhou: $(why $?)"
    sleep 1
    alive || fail "o shell caiu depois do clique na pílula"
    got=$(ipc panels get) || fail "ipc call panels get falhou: $(why $?)"
    row "clique na barra fundida" "$1" "${got:-(nenhum)}"
    [ "$got" = "$1" ] || fail "depois do clique na hora da barra fundida, o panels get trouxe \"$got\"; o esperado era \"${1:-nenhum}\""
    shot "$out/shots/$(printf '%02d' "$n")-clique-pilula.png" || fail "o grim não capturou o clique na pílula: $(why $?)"
}
ipc central open "" > /dev/null || fail "ipc call central open falhou: $(why $?)"
sleep 1
click_pill dashboard
click_pill dashboard
ipc panels close > /dev/null || fail "ipc call panels close falhou: $(why $?)"
sleep 1
# A barra sobre as janelas: sem o "Sempre visível sem janelas", ela fica
# escondida (o clique na altura da hora não abre nada) e o mouse encostado no
# topo a traz (o clique na hora abre o painel superior). No Hyprland, isso vale
# também com uma janela maximizada (só a tela cheia de verdade segura a troca
# de workspace); o sway da fumaça não tem o Hyprland, então o teste da
# maximizada fica no roteiro do container (dev/test.sh).
# hover_pill <rótulo> <esperado no panels get> [move]: com `move`, encosta o
# mouse no topo e desce até a hora com a barra descendo, num ponteiro só (no
# sway, o ponteiro some com o processo, e a barra recolheria); clica na hora e
# confere o painel.
hover_pill() {
    local got path=("960,21" click)
    n=$((n + 1))
    timeout "$CMD_TIMEOUT" python3 -I "$repo/ci/vclick.py" 960 600 move || fail "mover o ponteiro falhou: $(why $?)"
    sleep 1
    if [ "${3:-}" = move ]; then
        path=("960,0" 0.3 "960,21" 1 click)
    fi
    timeout "$CMD_TIMEOUT" python3 -I "$repo/ci/vclick.py" --path "${path[@]}" || fail "o clique na hora falhou: $(why $?)"
    sleep 1
    alive || fail "o shell caiu depois do clique na hora ($1)"
    got=$(ipc panels get) || fail "ipc call panels get falhou: $(why $?)"
    row "$1" "$2" "${got:-(nenhum)}"
    [ "$got" = "$2" ] || fail "$1: o panels get trouxe \"$got\"; o esperado era \"${2:-nenhum}\""
    shot "$out/shots/$(printf '%02d' "$n")-barra-hover.png" || fail "o grim não capturou $1: $(why $?)"
    ipc panels close > /dev/null || fail "ipc call panels close falhou: $(why $?)"
    sleep 1
}
set_config '{"barOnEmpty": false, "barPeek": false}'
hover_pill "barra escondida: clique na hora" ""
hover_pill "mouse no topo: clique na hora" dashboard move
set_config '{"barOnEmpty": true, "barPeek": true}'
for topic in appearance wallpaper displays idle nightlight launcher clipboard capture mouse keyboard glass \
    notifications panels bar dashboard power shortcuts credits about; do
    step settings settings open "$topic"
done
step themes panels open themes
step power panels open power

# Fase "área de transferência". clip_list [BUSCA]: os itens do `lucernad --json
# historico`, um por linha (id, tipo, 1 se a miniatura existe no disco, os
# trechos marcados em JSON), de uma leitura só (vazio se o daemon não
# responder).
clip_list() {
    timeout "$CMD_TIMEOUT" lucernad --json historico "$@" 2> /dev/null | python3 -c '
import json, os, sys
for line in sys.stdin:
    try:
        page = json.loads(line)
    except ValueError:
        continue
    items = page.get("items") if isinstance(page, dict) else None
    if isinstance(items, list):
        for item in items:
            thumb = item.get("thumb")
            found = int(isinstance(thumb, str) and os.path.isfile(thumb))
            print(item.get("id"), item.get("kind"), found, json.dumps(item.get("matches"), separators=(",", ":")), sep="\t")
        break
' || true
}
# clip_count: quantos itens o histórico tem.
clip_count() { clip_list | grep -c . || true; }
# offer <arquivo> <mime>...: o lucernad-selecao vira dono da seleção com o
# conteúdo do arquivo, no próprio grupo (encerrado no cleanup; ele sai sozinho
# quando outra cópia toma a seleção).
offer() {
    local file=$1
    shift
    setsid lucernad-selecao oferecer "$@" < "$file" >> "$out/selecao.log" 2>&1 &
    selecao_pids+=("$!")
}
# wait_count <n> <tentativas>: espera o histórico chegar a n itens (0,2 s por
# tentativa); o último valor fica em $count.
wait_count() {
    for _ in $(seq "$2"); do
        count=$(clip_count)
        [ "$count" = "$1" ] && return 0
        sleep 0.2
    done
    return 1
}
printf 'olá da fumaça' > "$work/texto"
offer "$work/texto" 'text/plain;charset=utf-8' text/plain
wait_count 1 25 || true
row "área de transferência" "texto observado em 5 s" "$count item(ns)"
[ "$count" = 1 ] || fail "o texto copiado pelo lucernad-selecao não entrou no histórico em 5 s ($count itens; veja lucernad.log e selecao.log)"
text_id=$(clip_list | awk -F '\t' '$2 == "text" { print $1 }')
offer "$out/shots/00-inicio.png" image/png
wait_count 2 25 || true
thumbs=$(clip_list | awk -F '\t' '$2 == "image" && $3 == 1' | grep -c . || true)
row "área de transferência" "a captura (image/png) com miniatura em 5 s" "$count itens, $thumbs com miniatura"
[ "$count" = 2 ] && [ "$thumbs" = 1 ] \
    || fail "a captura copiada não entrou no histórico com a miniatura em 5 s ($count itens, $thumbs imagem(ns) com o thumb no disco)"
printf 'segredo' > "$work/senha"
offer "$work/senha" text/plain x-kde-passwordManagerHint
sleep 1
count=$(clip_count)
row "área de transferência" "senha de fora (ainda 2 itens em 1 s)" "$count itens"
[ "$count" = 2 ] || fail "a cópia marcada com x-kde-passwordManagerHint mexeu no histórico ($count itens; o esperado eram 2)"
found=$(clip_list fumaca)
shown=${found//$'\t'/ }
row "área de transferência" "a busca \"fumaca\" acha o texto com o trecho" "${shown:-(nada)}"
[ "$(grep -c . <<< "$found")" = 1 ] && [ "$(cut -f1 <<< "$found")" = "$text_id" ] && [[ $(cut -f4 <<< "$found") == "[["* ]] \
    || fail "a busca \"fumaca\" não trouxe só o texto ($text_id) com matches (veio \"$found\")"
timeout "$CMD_TIMEOUT" lucernad copiar "$text_id" > /dev/null || fail "lucernad copiar $text_id falhou"
pasted=""
for _ in $(seq 25); do
    pasted=$(timeout "$CMD_TIMEOUT" lucernad-selecao ler text/plain 2> /dev/null || true)
    [ "$pasted" = "olá da fumaça" ] && break
    sleep 0.2
done
row "área de transferência" "colar de volta (lucernad copiar)" "${pasted:-(nada)}"
[ "$pasted" = "olá da fumaça" ] || fail "depois do lucernad copiar $text_id, a seleção não trouxe o texto em 5 s (veio \"$pasted\")"
alive || fail "o shell caiu na fase da área de transferência"
# Colar de volta pelo painel, com o teclado: com outra cópia por cima, abrir
# o painel, buscar "fumaca" e Enter põem o texto de volta na seleção. O colar
# automático sai antes (ele chama o hyprctl, que o sway não tem). O Enter só
# vai depois de o item escolhido no painel (ipc call clipboard current) ser o
# texto: a busca do painel espera um instante antes de pedir ao lucernad.
set_config '{"clipboardPaste": false}'
printf 'texto qualquer' > "$work/outro"
offer "$work/outro" 'text/plain;charset=utf-8' text/plain
wait_count 3 25 || fail "a segunda cópia de texto não entrou no histórico em 5 s ($count itens; veja lucernad.log e selecao.log)"
# clip_current: o item escolhido no painel é o texto; o último fica em $chosen.
clip_current() {
    chosen=$(ipc clipboard current) || fail "ipc call clipboard current falhou: $(why $?)"
    [ "$chosen" = "$text_id" ]
}
n=$((n + 1))
ipc clipboard open > /dev/null || fail "ipc call clipboard open falhou: $(why $?)"
wait_until 5 panel_is clipboard || fail "o painel da área de transferência não abriu em 5 s (o panels get trouxe \"$got\")"
vkey type fumaca || fail "o teclado virtual não digitou \"fumaca\" no painel da área de transferência: $(why $?)"
if ! wait_until 5 clip_current; then
    row "área de transferência pelo teclado" "a busca \"fumaca\" escolhe o texto ($text_id) em 5 s" "${chosen:-(nenhum)}"
    fail "depois de digitar \"fumaca\" no painel, o item escolhido não virou o texto ($text_id) em 5 s (veio \"$chosen\"; o texto chegou ao campo?)"
fi
# pasted_is <texto>: a seleção traz o texto; o último lido fica em $pasted.
pasted_is() {
    pasted=$(timeout "$CMD_TIMEOUT" lucernad-selecao ler text/plain 2> /dev/null || true)
    [ "$pasted" = "$1" ]
}
# Antes do Enter, a seleção é a outra cópia: a volta do texto vem do Enter.
wait_until 5 pasted_is "texto qualquer" || true
row "área de transferência pelo teclado" "a seleção antes do Enter é \"texto qualquer\"" "${pasted:-(nada)}"
[ "$pasted" = "texto qualquer" ] || fail "antes do Enter no painel, a seleção devia ser \"texto qualquer\" (veio \"$pasted\"; veja selecao.log)"
shot "$out/shots/$(printf '%02d' "$n")-clipboard-teclado.png" || fail "o grim não capturou o painel com a busca: $(why $?)"
vkey key Return || fail "o teclado virtual não mandou o Enter no painel da área de transferência: $(why $?)"
wait_until 5 pasted_is "olá da fumaça" || true
row "área de transferência pelo teclado" "buscar \"fumaca\" e Enter devolve \"olá da fumaça\"" "${pasted:-(nada)}"
[ "$pasted" = "olá da fumaça" ] || fail "depois de buscar \"fumaca\" e Enter no painel, a seleção não trouxe o texto em 5 s (veio \"$pasted\")"
wait_until 5 panel_is "" || fail "o painel da área de transferência continuou aberto depois do Enter (o panels get trouxe \"$got\")"
set_config '{"clipboardPaste": true}'
alive || fail "o shell caiu no colar de volta pelo painel"
step clipboard clipboard open
step capture capture open shot
step overview overview toggle

# Fase "brilho". backlight_percent: o percent da tela `backlight` no `lucernad
# --json brilho` (vazio se o daemon não responder ou a tela não vier).
backlight_percent() {
    timeout "$CMD_TIMEOUT" lucernad --json brilho 2> /dev/null | python3 -c '
import json, sys
for line in sys.stdin:
    try:
        page = json.loads(line)
    except ValueError:
        continue
    screens = page.get("screens") if isinstance(page, dict) else None
    if isinstance(screens, list):
        for screen in screens:
            if isinstance(screen, dict) and screen.get("id") == "backlight" and not screen.get("error"):
                print(screen.get("percent"))
        break
' || true
}
# wait_power <valor>: espera até 2 s o arquivo brightness da árvore falsa
# chegar ao valor; o último lido fica em $power.
wait_power() {
    for _ in $(seq 10); do
        power=$(cat "$power_file" 2> /dev/null || true)
        [ "$power" = "$1" ] && return 0
        sleep 0.2
    done
    return 1
}
percent=""
for _ in $(seq 25); do
    percent=$(backlight_percent)
    [ "$percent" = 50 ] && break
    sleep 0.2
done
row "brilho" "tela integrada falsa em 50% em 5 s" "${percent:-(não veio)}"
[ "$percent" = 50 ] || fail "o lucernad --json brilho não trouxe a tela backlight em 50% em 5 s (veio \"$percent\"; veja lucernad.log)"
n=$((n + 1))
ipc brightness up > /dev/null || fail "ipc call brightness up falhou: $(why $?)"
wait_power 550 || true
row "brilho" "tecla: o arquivo em 550 em 2 s" "${power:-(vazio)}"
[ "$power" = 550 ] || fail "depois do ipc call brightness up, o brightness da árvore falsa não chegou a 550 em 2 s (veio \"$power\")"
shot "$out/shots/$(printf '%02d' "$n")-osd-brilho.png" || fail "o grim não capturou o OSD do brilho: $(why $?)"
for _ in $(seq 10); do
    ipc brightness up > /dev/null || fail "ipc call brightness up (rajada) falhou: $(why $?)"
done
wait_power 1000 || true
row "brilho" "rajada de 10 teclas: o arquivo em 1000 em 2 s" "${power:-(vazio)}"
[ "$power" = 1000 ] || fail "depois de 10 ipc call brightness up, o brightness da árvore falsa não chegou a 1000 em 2 s (veio \"$power\")"
alive || fail "o shell caiu na fase do brilho"
n=$((n + 1))
ipc central open "" > /dev/null || fail "ipc call central open falhou: $(why $?)"
sleep 1
shot "$out/shots/$(printf '%02d' "$n")-central-brilho.png" || fail "o grim não capturou a central com o brilho: $(why $?)"
ipc panels close > /dev/null || fail "ipc call panels close falhou: $(why $?)"

# Fase "modo jogo". game_effects: "sim" com o desfoque, as sombras e as
# animações do Hyprland falso desligados (o estado.json dele), senão o estado.
game_effects() {
    python3 -I -c '
import json, sys
try:
    s = json.load(open(sys.argv[1]))
except (OSError, ValueError):
    print("(sem estado)")
    sys.exit()
keys = ["decoration:blur:enabled", "decoration:shadow:enabled", "animations:enabled"]
print("sim" if all(s.get(k) is False for k in keys) else " ".join(f"{k}={s.get(k)}" for k in keys))
' "$hypr_state"
}
# wait_game <estado esperado do Hyprland falso> <começo do game get>: espera
# até 5 s os dois; o último lido fica em $hypr e $game.
wait_game() {
    for _ in $(seq 25); do
        if [ "$1" = desligado ]; then
            hypr=$(cat "$hypr_state" 2> /dev/null || true)
            [ "$hypr" = "$hypr_before" ] && hypr="igual ao começo"
        else
            hypr=$(game_effects)
        fi
        game=$(ipc game get 2> /dev/null || true)
        [ "$hypr" = "$2" ] && [[ $game == "$1"* ]] && return 0
        sleep 0.2
    done
    return 1
}
timeout "$CMD_TIMEOUT" lucernad jogo ligar > /dev/null || fail "o lucernad jogo ligar falhou (veja lucernad.log)"
wait_game ligado sim || true
row "modo jogo" "ligar: os efeitos do Hyprland falso desligados e o game get ligado em 5 s" "$hypr; ${game:-(sem resposta)}"
[ "$hypr" = sim ] || fail "depois do lucernad jogo ligar, o Hyprland falso não ficou sem desfoque, sombras e animações em 5 s (veio \"$hypr\"; veja hypr-fake.log e lucernad.log)"
[[ $game == ligado* ]] || fail "depois do lucernad jogo ligar, o ipc call game get não começou com \"ligado\" em 5 s (veio \"$game\")"
sleep 1
n=$((n + 1))
shot "$out/shots/$(printf '%02d' "$n")-modo-jogo.png" || fail "o grim não capturou o modo jogo: $(why $?)"
timeout "$CMD_TIMEOUT" lucernad jogo desligar > /dev/null || fail "o lucernad jogo desligar falhou (veja lucernad.log)"
wait_game desligado "igual ao começo" || true
row "modo jogo" "desligar: as cinco opções como no começo e o game get desligado em 5 s" "$hypr; ${game:-(sem resposta)}"
[ "$hypr" = "igual ao começo" ] || fail "depois do lucernad jogo desligar, o Hyprland falso não voltou ao estado do começo em 5 s (começo: $hypr_before; veio: $hypr)"
[ "$game" = desligado ] || fail "depois do lucernad jogo desligar, o ipc call game get não voltou a \"desligado\" em 5 s (veio \"$game\")"
# A lista "nunca" de fábrica: a que o shell leu (`ipc call game defaults`)
# precisa ser a do `game.defaults` do lucernad, pedida direto no socket (5 s).
# daemon_never: a do daemon, separada por espaços (vazia se não responder).
daemon_never() {
    timeout "$CMD_TIMEOUT" python3 -I -c '
import json, socket, sys
s = socket.socket(socket.AF_UNIX)
s.connect(sys.argv[1])
f = s.makefile("rw")
def call(i, method, params):
    f.write(json.dumps({"jsonrpc": "2.0", "id": i, "method": method, "params": params}) + "\n")
    f.flush()
    for line in f:
        m = json.loads(line)
        if m.get("id") == i:
            return m
call(1, "lucerna.hello", {"protocol": "1.0", "client": "fumaca", "app": "lucernad"})
r = call(2, "game.defaults", {})
print(" ".join(r["result"]["never"]) if "result" in r else "erro: " + json.dumps(r.get("error")))
' "$lucernad_sock" 2> /dev/null || true
}
want_never=$(daemon_never)
for _ in $(seq 25); do
    shell_never=$(ipc game defaults 2> /dev/null || true)
    [ -n "$want_never" ] && [ "$shell_never" = "$want_never" ] && break
    sleep 0.2
done
row "modo jogo" "a nunca de fábrica lida pelo shell igual à do game.defaults em 5 s" "${shell_never:-(vazia)}"
if [ -z "$want_never" ] || [[ $want_never == erro:* ]]; then
    fail "o game.defaults do lucernad não respondeu com a lista \"nunca\" (veio \"$want_never\"; veja lucernad.log)"
fi
[ "$shell_never" = "$want_never" ] || fail "a lista \"nunca\" de fábrica do ipc call game defaults não é a do game.defaults em 5 s (shell: \"$shell_never\"; lucernad: \"$want_never\")"
alive || fail "o shell caiu na fase do modo jogo"

# Fase "rede". web_state <tópico>: o resumo do web.weather ("<state> <dias>
# dias") ou do web.lyrics ("<state> <source> <linhas> linhas") no `lucernad
# --json status`, de uma leitura só (vazio se o daemon não responder).
web_state() {
    timeout "$CMD_TIMEOUT" lucernad --json status 2> /dev/null | python3 -c '
import json, sys
topic = sys.argv[1]
for line in sys.stdin:
    try:
        state = json.loads(line)
    except ValueError:
        continue
    data = state.get(topic) if isinstance(state, dict) else None
    if isinstance(data, dict):
        if topic == "web.weather":
            print(data.get("state"), len(data.get("daily") or []), "dias")
        else:
            print(data.get("state"), data.get("source") or "-", len(data.get("lines") or []), "linhas")
        break
' "$1" || true
}
# wait_web <tópico> <esperado>: espera até 5 s o web_state chegar ao esperado;
# o último fica em $web.
wait_web() {
    for _ in $(seq 25); do
        web=$(web_state "$1")
        [ "$web" = "$2" ] && return 0
        sleep 0.2
    done
    return 1
}
ipc weather search Cacau > /dev/null || fail "ipc call weather search Cacau falhou: $(why $?)"
city=""
for _ in $(seq 25); do
    city=$(ipc weather choose 0) || fail "ipc call weather choose 0 falhou: $(why $?)"
    [ -n "$city" ] && break
    sleep 0.2
done
row "rede" "cidade escolhida em 5 s" "${city:-(nenhuma)}"
[ "$city" = "Cacaulândia, Rondônia, BR" ] \
    || fail "depois do ipc call weather search Cacau, o weather choose 0 não devolveu \"Cacaulândia, Rondônia, BR\" em 5 s (veio \"$city\"; veja web-fake.log e lucernad.log)"
# A previsão só é buscada com assinante: a aba Clima aberta assina o web.weather.
n=$((n + 1))
ipc dashboard open weather > /dev/null || fail "ipc call dashboard open weather falhou: $(why $?)"
wait_web web.weather "ready 7 dias" || true
row "rede" "previsão em 5 s" "${web:-(sem resposta)}"
[ "$web" = "ready 7 dias" ] || fail "com a aba Clima aberta, o web.weather não chegou a ready com 7 dias em 5 s (veio \"$web\"; veja web-fake.log e lucernad.log)"
sleep 1
alive || fail "o shell caiu com a aba Clima aberta"
shot "$out/shots/$(printf '%02d' "$n")-clima.png" || fail "o grim não capturou a aba Clima: $(why $?)"
ipc panels close > /dev/null || fail "ipc call panels close falhou: $(why $?)"
# A letra só é buscada com assinante: a aba Mídia aberta assina o web.lyrics.
n=$((n + 1))
ipc dashboard open media > /dev/null || fail "ipc call dashboard open media falhou: $(why $?)"
wait_web web.lyrics "found lrclib 4 linhas" || true
row "rede" "letra em 5 s" "${web:-(sem resposta)}"
[ "$web" = "found lrclib 4 linhas" ] || fail "com a aba Mídia aberta, o web.lyrics não chegou a found da lrclib com 4 linhas em 5 s (veio \"$web\"; veja web-fake.log e lucernad.log)"
sleep 1
alive || fail "o shell caiu com a letra na aba Mídia"
shot "$out/shots/$(printf '%02d' "$n")-letra.png" || fail "o grim não capturou a letra: $(why $?)"
ipc panels close > /dev/null || fail "ipc call panels close falhou: $(why $?)"
for source in "/lrclib/api/get?" "/forecast/v1/forecast?" "/geocoding/v1/search?"; do
    grep -qF "\"GET $source" "$out/web-fake.log" \
        || fail "o log do servidor falso não tem nenhum pedido GET $source (veja web-fake.log)"
done
row "rede" "um pedido de cada fonte no servidor falso" "$(grep -c '"GET ' "$out/web-fake.log") pedido(s)"

# Fase "lucerna-hello": o app de exemplo do SDK (dev/lucerna-sdk.sh, na
# revisão de dev/lucerna-sdk.rev) roda junto do shell e do lucernad, com o
# manifesto na raiz de apps da fumaça. Sem systemd, a CLI sobe o serviço
# sozinha (o log em $XDG_STATE_HOME/lucerna/hello/serve.log). Confere pela
# linha de comando: o contador vai a 3 e volta a 0, sem derrubar o shell nem
# o lucernad. O item `counter` na barra fica de fora por enquanto: o shell
# ainda não serve o shell.sock (o lado dele do protocolo dos apps; ver as
# Pendências, "Host de painéis dos apps").
install -D -m 644 /opt/lucerna-sdk/share/lucerna/apps/hello.json "$XDG_DATA_HOME/lucerna/apps/hello.json" \
    || fail "não consegui instalar o manifesto do lucerna-hello em $XDG_DATA_HOME/lucerna/apps"
# hello_is <valor>: o value do tópico counter no `lucerna-hello --json status`
# (um objeto JSON, uma chave por tópico); o último fica em $hello.
hello_is() {
    hello=$(timeout "$CMD_TIMEOUT" lucerna-hello --json status 2> /dev/null | python3 -I -c '
import json, sys
try:
    print(json.load(sys.stdin)["counter"]["value"])
except (ValueError, KeyError, TypeError):
    pass
' || true)
    [ "$hello" = "$1" ]
}
timeout "$CMD_TIMEOUT" lucerna-hello add 3 > /dev/null || fail "o lucerna-hello add 3 falhou: $(why $?) (veja hello.log)"
wait_until 5 hello_is 3 || true
row "lucerna-hello" "add 3: contador 3 em 5 s" "${hello:-(sem resposta)}"
[ "$hello" = 3 ] || fail "depois do lucerna-hello add 3, o contador não chegou a 3 em 5 s (veio \"$hello\"; veja hello.log)"
alive || fail "o shell caiu com o lucerna-hello rodando"
timeout "$CMD_TIMEOUT" lucernad --json status > /dev/null || fail "o lucernad parou de responder com o lucerna-hello rodando: $(why $?)"
row "lucerna-hello" "shell, lucernad e hello juntos" "os três respondem"
timeout "$CMD_TIMEOUT" lucerna-hello reset > /dev/null || fail "o lucerna-hello reset falhou: $(why $?) (veja hello.log)"
wait_until 5 hello_is 0 || true
row "lucerna-hello" "reset: contador 0 em 5 s" "${hello:-(sem resposta)}"
[ "$hello" = 0 ] || fail "depois do lucerna-hello reset, o contador não voltou a 0 em 5 s (veio \"$hello\"; veja hello.log)"

# Fase "lucernad fora": o daemon para, o shell nota e as abas que leem dele
# mostram o "indisponível" (as capturas desses quatro passos).
stop_group "$lucernad_pid"
lucernad_pid=""
if ! wait_log "lucerna: sem conexão com o lucernad"; then
    row "lucernad fora" "o shell nota em 10 s" "(não notou)"
    fail "o shell não notou a saída do lucernad em 10 s"
fi
row "lucernad fora" "o shell nota em 10 s" "lucerna: sem conexão com o lucernad"
step dashboard dashboard open performance
step dashboard dashboard open overview
step dashboard dashboard open weather
step settings settings open idle

# Fase "logind": o Suspend do falso emite o PrepareForSleep(true) e espera o
# inibidor delay do shell (até 5 s); o shell bloqueia e só solta o inibidor com
# o bloqueio na tela (secure) e o LockedHint ligado.
# logind_call <método>: um método do controle (org.lucerna.Test) do falso.
logind_call() {
    timeout 20 gdbus call --address "$logind_bus" --dest org.freedesktop.login1 \
        --object-path /org/lucerna/Test --method "org.lucerna.Test.$1"
}
# logind_status <expressão>: o valor (Python, sobre o dict `s`) do Status do falso.
logind_status() {
    logind_call Status 2> /dev/null | python3 -I -c '
import ast, json, sys
s = json.loads(ast.literal_eval(sys.stdin.read())[0])
print(json.dumps(eval(sys.argv[1])))' "$1"
}
# wait_held <passo>: espera até 10 s pelo inibidor delay do shell no falso.
wait_held() {
    local held=""
    for _ in $(seq 50); do
        held=$(logind_status 's["delayHeld"] > 0') || true
        [ "$held" = true ] && break
        sleep 0.2
    done
    row "logind" "$1" "delayHeld ${held:-(sem resposta)}"
    [ "$held" = true ] || fail "logind: $1 — o shell não segurou o inibidor delay em 10 s (veja shell.log e logind-fake.log)"
}
# wait_locked <esperado> <passo>: espera até 5 s pelo session isLocked.
wait_locked() {
    local got=""
    for _ in $(seq 25); do
        got=$(ipc session isLocked) || fail "ipc call session isLocked falhou: $(why $?)"
        [ "$got" = "$1" ] && break
        sleep 0.2
    done
    row "logind" "$2" "isLocked $got"
    [ "$got" = "$1" ] || fail "logind: $2 — o session isLocked ficou em \"$got\" (esperado \"$1\" em 5 s)"
}
wait_held "o inibidor delay ao iniciar"
asked=""
for _ in $(seq 25); do
    asked=$(logind_status 's["canHibernateAsked"] > 0') || true
    [ "$asked" = true ] && break
    sleep 0.2
done
row "logind" "o CanHibernate perguntado na partida" "${asked:-(sem resposta)}"
[ "$asked" = true ] || fail "logind: o shell não perguntou o CanHibernate ao logind falso (veja shell.log e logind-fake.log)"
# O falso responde "na" ao CanHibernate desde a partida (sem SetCanHibernate).
set_config '{"batteryCriticalAction": "hibernate"}'
action=$(ipc energy criticalAction) || fail "ipc call energy criticalAction falhou: $(why $?)"
row "logind" "o Hibernar sem hibernação disponível suspende" "${action:-(nada)}"
[ "$action" = suspend ] || fail "logind: com o Hibernar escolhido e o CanHibernate \"na\", a ação do nível crítico devia ser \"suspend\" (veio \"$action\")"
set_config '{"batteryCriticalAction": "none"}'
logind_call Suspend > /dev/null || fail "o org.lucerna.Test.Suspend do logind falso falhou: $(why $?)"
sleep_state=$(logind_status '[s["lastSleep"]["timedOut"], s["lastSleep"]["lockedHintAtSleep"], s["lastSleep"]["releasedMs"]]') || true
row "logind" "Suspend: timedOut false, LockedHint ao dormir" "${sleep_state:-(sem resposta)}"
case "$sleep_state" in
    "[false, true, "*) ;;
    *) fail "logind: o Suspend devia soltar o inibidor antes do prazo com o LockedHint ligado ([timedOut, lockedHintAtSleep, releasedMs] veio \"$sleep_state\"; veja shell.log e logind-fake.log)" ;;
esac
alive || fail "o shell caiu na suspensão do logind falso"
wait_locked true "Suspend bloqueia"
n=$((n + 1))
shot "$out/shots/$(printf '%02d' "$n")-logind-dormir.png" || fail "o grim não capturou o bloqueio do logind: $(why $?)"
wait_held "o inibidor de novo ao acordar"
logind_call UnlockSession > /dev/null || fail "o org.lucerna.Test.UnlockSession falhou: $(why $?)"
wait_locked false "UnlockSession desbloqueia"
logind_call LockSession > /dev/null || fail "o org.lucerna.Test.LockSession falhou: $(why $?)"
wait_locked true "LockSession bloqueia"
logind_call UnlockSession > /dev/null || fail "o org.lucerna.Test.UnlockSession falhou: $(why $?)"
wait_locked false "UnlockSession no fim"

# O qs sem supervisor na sessão Lucerna sai sem abrir nada (o log dele fica
# fora do shell.log: o aviso é o esperado).
env -u LUCERNA_SUPERVISED LUCERNA_SESSION=1 setsid qs -c lucerna > "$out/unsupervised.log" 2>&1 < /dev/null &
dup_pid=$!
for _ in $(seq 50); do
    kill -0 "$dup_pid" 2> /dev/null || break
    sleep 0.2
done
if kill -0 "$dup_pid" 2> /dev/null; then
    kill -TERM -- "-$dup_pid" 2> /dev/null || kill "$dup_pid" 2> /dev/null || true
    row "qs sem supervisor na sessão Lucerna" "sai em 10 s" "(não saiu)"
    fail "o qs com LUCERNA_SESSION=1 e sem LUCERNA_SUPERVISED não saiu em 10 s (veja unsupervised.log)"
fi
dup_code=0
wait "$dup_pid" || dup_code=$?
grep -qF "este qs sai" "$out/unsupervised.log" \
    || fail "o qs sem supervisor saiu (código $dup_code) sem a linha \"este qs sai\" no log (veja unsupervised.log)"
[ "$dup_code" -eq 0 ] || fail "o qs sem supervisor saiu com código $dup_code (veja unsupervised.log)"
alive || fail "o shell caiu com o qs sem supervisor"
row "qs sem supervisor na sessão Lucerna" "sai em 10 s, código 0, com a linha no log" "código $dup_code"

# Repouso: o shell fica parado alguns segundos depois do último passo, para o
# que chega tarde (um Timer, uma resposta assíncrona, o efeito do último
# panels close) cair no log antes do veredito.
sleep 5
alive || fail "o shell caiu no repouso depois do último passo"
ipc cov dump > "$work/hits-smoke.txt" || fail "não consegui ler a cobertura (ipc call cov dump falhou: $(why $?))"
alive || fail "o shell caiu no fim da fumaça"
row "shell vivo depois de 5 s de repouso" "sim" "sim"

# Encerra o shell antes do veredito, pelo PID dele (qs kill --pid, a saída
# limpa do Quickshell), e espera o fim: o log conferido é o final, com o
# encerramento, e é o mesmo que vai para o artefato.
qs kill --pid "$shell_pid" > "$out/kill.log" 2>&1 || true
for _ in $(seq 40); do
    alive || break
    sleep 0.25
done
if alive; then
    row "shell encerrado (qs kill)" "em 10 s, código 0" "(não encerrou)"
    fail "o shell não encerrou em 10 s depois do qs kill --pid $shell_pid"
fi
code=0
wait "$qs_pid" || code=$?
qs_pid=""
clean_log
row "shell encerrado (qs kill)" "em 10 s, código 0" "código $code"
[ "$code" -eq 0 ] || fail "o shell encerrou com código $code depois do qs kill (veja shell.log)"

# A unidade numa cópia separada (nunca na pasta de config do shell que está
# rodando), instrumentada igual (--all), para a cobertura informativa juntar as
# duas. As chaves são caminhos relativos, iguais nas duas cópias. A conferência
# (código, RESULT e SUITE de cada teste) é a mesma do ci/unit.sh.
unit="$work/unit"
copy_repo "$unit" || fail "não consegui copiar o repositório para a cópia da unidade"
python3 "$repo/ci/coverage.py" instrument "$unit" --all > /dev/null || fail "a instrumentação da cópia da unidade falhou (veja acima)"
unit_suites "$unit" || fail "unidade na cópia da fumaça: $UNIT_ERROR"
unit_run "$unit" "$out/unit-smoke.log" > /dev/null || fail "unidade na cópia da fumaça: $UNIT_ERROR"
row "unidade na cópia separada" "failed=0" "$UNIT_RESULT"

# O relatório é informativo (sem --gate): nem ele nem um coverage.md que falte
# derrubam a fumaça.
python3 "$repo/ci/coverage.py" report "$cfg" "$out/unit-smoke.log" "$work/hits-smoke.txt" --md "$out/coverage.md" \
    > "$out/coverage.txt" || echo "aviso: o relatório informativo da cobertura falhou (veja coverage.txt)" >&2
head -n 1 "$out/coverage.txt" 2> /dev/null || true
{
    printf '\n'
    cat "$out/coverage.md" 2> /dev/null || printf '**Cobertura:** o relatório não foi gerado (informativo).\n'
} >> "$summary"

logs_checked=1
python3 "$repo/ci/logcheck.py" "$repo/ci/tolerated.txt" "$out/shell.log" "$out/sway.log" \
    || fail "há avisos ou erros fora do ci/tolerated.txt (listados acima)"
echo "fumaça: ok ($n passos)"
