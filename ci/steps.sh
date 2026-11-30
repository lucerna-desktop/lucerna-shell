# shellcheck shell=bash disable=SC2154,SC2034 # repo e out vêm de quem carrega; os *_pid ficam para ele
# Funções de passo e asserção dos roteiros com o shell rodando (a fumaça, e o
# job hypr depois). Carregue depois do ci/lib.sh com:
#   . "$repo/ci/steps.sh"
# Quem carrega define antes: `repo` (a raiz do repositório), `out` (a pasta de
# saída, com o summary.md) e `CMD_TIMEOUT` (o teto, em segundos, de cada
# `ipc call`, captura ou tecla). Se definir uma função `on_fail`, o `fail` a
# chama antes de sair (o diagnóstico próprio do roteiro: o fim dos logs).
#
#   summary_init <título>
#       Cria o $out/summary.md com "## <título>" e o cabeçalho da tabela
#       (passo, esperado, veio); o caminho fica em `summary`.
#   row <passo> <esperado> <veio>
#       Uma linha da tabela.
#   fail <mensagem>
#       Reprova: "ERRO:" no stderr, "**Falhou:**" no summary, o `on_fail` (se
#       houver) e sai com 1.
#   why <código>
#       O texto do código de saída de um comando com `timeout` (124 é o timeout).
#   stop_group <pid>
#       Encerra o grupo de processos que <pid> lidera (TERM; KILL se sobrar
#       alguém depois de 5 s) e o recolhe. Nunca por nome.
#   ipc <args...> / shot <arquivo> / vkey <args...>
#       O `qs ipc call` do shell, a captura (grim) e o teclado virtual
#       (ci/vkey.py), todos com o timeout: um shell ou compositor travado não
#       deixa o job parado até o limite do workflow, sem diagnóstico.
#   wait_until <segundos> <comando...>
#       Repete o comando a cada 0,2 s até ele passar (código 0) ou o prazo
#       (pelo relógio) acabar (código 1). A espera é pela condição, nunca um
#       sleep fixo.
#   set_config <json>
#       Mescla o objeto no config.json do shell (em $XDG_STATE_HOME/quickshell),
#       que vigia o arquivo e recarrega, e espera 1 s pelo recarregamento.
#   start_session_bus
#       Sobe um D-Bus de sessão próprio em $XDG_RUNTIME_DIR/bus (no grupo
#       dbus_pid, log em $out/dbus.log) e exporta o DBUS_SESSION_BUS_ADDRESS
#       e o PIPEWIRE_RUNTIME_DIR. Nunca o do host.
#   start_audio
#       O PipeWire e o WirePlumber próprios (pipewire_pid, wireplumber_pid),
#       com os ci/audio/*.conf: sem os monitores de hardware, só o sink nulo
#       lucerna-nulo, esperado até 10 s.
#   logind_call <método> / logind_status <expressão>
#       Um método do controle (org.lucerna.Test) do logind falso, no
#       $logind_bus de quem carrega, e o valor (Python, sobre o dict `s`) do
#       Status dele.
#   config_value <chave>
#       O valor JSON da chave no mesmo config.json ("null" se ela não está lá).

summary_init() {
    summary="$out/summary.md"
    {
        printf '## %s\n\n' "$1"
        printf '| Passo | Esperado | Veio |\n| --- | --- | --- |\n'
    } > "$summary"
}

row() {
    printf '| %s | %s | %s |\n' "$1" "$2" "$3" >> "$summary"
}

fail() {
    echo "ERRO: $*" >&2
    printf '\n**Falhou:** %s\n' "$*" >> "$summary"
    if declare -F on_fail > /dev/null; then
        on_fail || true
    fi
    exit 1
}

why() {
    if [ "$1" -eq 124 ]; then
        echo "timeout de $CMD_TIMEOUT s (o shell travou ou não respondeu; o log do shell tem o trecho)"
    else
        echo "código $1"
    fi
}

stop_group() {
    local pid=$1
    [ -n "$pid" ] || return 0
    kill -TERM -- "-$pid" 2> /dev/null || true
    for _ in $(seq 20); do
        kill -0 -- "-$pid" 2> /dev/null || break
        sleep 0.25
    done
    kill -KILL -- "-$pid" 2> /dev/null || true
    wait "$pid" 2> /dev/null || true
}

ipc() { timeout "$CMD_TIMEOUT" qs -c lucerna ipc call "$@"; }
shot() { timeout "$CMD_TIMEOUT" grim "$1"; }
vkey() { timeout "$CMD_TIMEOUT" python3 -I "$repo/ci/vkey.py" "$@"; }

wait_until() {
    # O prazo pelo relógio (o EPOCHREALTIME só com os dígitos: microssegundos),
    # não por tentativas: um comando lento não estica o prazo. A última
    # tentativa começa antes de ele acabar.
    local end=$((${EPOCHREALTIME//[!0-9]/} + $1 * 1000000))
    shift
    while :; do
        "$@" && return 0
        [ "${EPOCHREALTIME//[!0-9]/}" -lt "$end" ] || return 1
        sleep 0.2
    done
}

set_config() {
    local file
    file=$(find "$XDG_STATE_HOME/quickshell" -name config.json -print -quit)
    [ -n "$file" ] || fail "não achei o config.json do shell em $XDG_STATE_HOME/quickshell"
    python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); d.update(json.loads(sys.argv[2])); json.dump(d, open(sys.argv[1], "w"), indent=4)' "$file" "$1" \
        || fail "não consegui mudar o config.json ($1)"
    sleep 1
}

config_value() {
    local file
    file=$(find "$XDG_STATE_HOME/quickshell" -name config.json -print -quit)
    [ -n "$file" ] || fail "não achei o config.json do shell em $XDG_STATE_HOME/quickshell"
    python3 -I -c 'import json, sys; print(json.dumps(json.load(open(sys.argv[1])).get(sys.argv[2])))' "$file" "$1"
}

start_session_bus() {
    # O PIPEWIRE_REMOTE herdado sai: nada fala com o PipeWire do host.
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
}

start_audio() {
    local sink=0
    install -D -m 644 "$repo/ci/audio/pipewire.conf" "$XDG_CONFIG_HOME/pipewire/pipewire.conf.d/pipewire.conf"
    install -D -m 644 "$repo/ci/audio/wireplumber.conf" "$XDG_CONFIG_HOME/wireplumber/wireplumber.conf.d/wireplumber.conf"
    setsid pipewire > "$out/pipewire.log" 2>&1 &
    pipewire_pid=$!
    setsid wireplumber > "$out/wireplumber.log" 2>&1 &
    wireplumber_pid=$!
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
}

logind_call() {
    timeout 20 gdbus call --address "$logind_bus" --dest org.freedesktop.login1 \
        --object-path /org/lucerna/Test --method "org.lucerna.Test.$1"
}

logind_status() {
    logind_call Status 2> /dev/null | python3 -I -c '
import ast, json, sys
s = json.loads(ast.literal_eval(sys.stdin.read())[0])
print(json.dumps(eval(sys.argv[1])))' "$1"
}
