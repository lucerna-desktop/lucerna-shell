# Testes ponta a ponta (Marco 1)

Data: 2026-11-30. Item "Testes ponta a ponta" do Marco 1 nas Pendências (aprovado em 2026-11-06).

## Intenção

O usuário quer trocar o KDE pelo Lucerna no dia a dia. Antes do greeter (Marco 2), das integrações (Marco 3) e da troca, os fluxos de verdade precisam de testes que rodem sozinhos em todo PR, para que essas peças já nasçam cobertas e regressões não apareçam só na mão. Hoje a fumaça do CI (`ci/smoke.sh`, sway headless, `WLR_RENDERER=pixman`) sobe shell e lucernad reais, abre painéis por `qs ipc`, clica com `ci/vclick.py` e confere efeitos; o Hyprland é simulado (`ci/hypr-fake.py`); não há teclado virtual, nem app do SDK junto, nem sessão/supervisor/bloqueio com um Hyprland de verdade.

## Decisões do usuário

- Neste marco entram as **camadas 1 e 2**. A camada 3 (comparação visual com referência por tema) fica como pendência futura, depois do greeter.
- Abordagem **(A) dois jobs**: a fumaça no sway continua e ganha fluxos completos e o lucerna-hello (camada 1); um **job novo `hypr`** roda num Hyprland de verdade (camada 2). O job `hypr` entra **fora dos checks obrigatórios por algumas semanas**; depois, se estável, o usuário decide torná-lo obrigatório.
- A abordagem (B), migrar a fumaça inteira para o Hyprland e aposentar o sway e o `hypr-fake.py`, fica **anotada nas Pendências para depois**.

## Achados das sondas (2026-11-30)

- O Hyprland 0.57 (aquamarine 0.16) não sobe sem um dispositivo DRM: no contêiner do CI puro falha com "no allocator available"; aninhado no sway pixman falha por falta de dmabuf.
- No runner `ubuntu-latest` (kernel azure), `sudo modprobe vkms` cria um `/dev/dri/cardN` sem pacote extra. Num `archlinux:latest` com `--device /dev/dri`, o Hyprland sobe por llvmpipe com `LIBSEAT_BACKEND=noop AQ_DRM_DEVICES=/dev/dri/cardN LIBGL_ALWAYS_SOFTWARE=1`, como usuário comum (com permissão nos nós do `/dev/dri`). `hyprctl`, `grim` (~0,3 s), binds da config Lua, `hyprctl eval` (não existe `hyprctl keyword` com config Lua), `ci/vclick.py` e o `qs` (barra e papel desenhados) funcionam. Job da sonda: ~1 min, quase todo no `pacman`.
- O `wtype` **não dispara binds** do Hyprland (as teclas chegam como texto); um teclado virtual próprio (`zwp_virtual_keyboard_v1` com o keymap "us" completo, o `vkey.py` da sonda) dispara.
- O número do card do vkms muda: achar pelo driver em `/sys/class/drm/*/device/driver`.
- O `modprobe` só roda num job **sem** `container:`; o contêiner Arch sobe com `docker run` à mão.
- Scripts e logs da sonda: `/tmp/claude-1000/-home-eduardo8006-Documentos-projetos-lucerna-shell/7d874753-9c76-45d0-86a7-b959f43c133f/scratchpad/sonda-vkms/` (copiar o que servir para o repositório; a pasta é temporária).

## Objetivos

### Camada 1 — a fumaça (sway) com fluxos completos

- **Teclado virtual** compartilhado (`ci/vkey.py`, no molde do `ci/vclick.py`: só biblioteca padrão do Python, protocolo Wayland direto), usado para digitar e mandar teclas.
- **Fluxo do lançador:** abrir, digitar o nome de um app de teste (um `.desktop` falso instalado na raiz de dados do teste, que grava um arquivo ao rodar), confirmar com Enter e conferir que o app rodou e que o lançador fechou.
- **App do SDK junto:** o `lucerna-hello` (repo `lucerna-sdk`, `apps/lucerna-hello`) compilado numa revisão fixa (`dev/lucerna-sdk.rev`, com cache como o do lucernad), manifesto `data/hello.json` instalado na raiz de apps do teste; `lucerna-hello add 3` e conferir que o item `counter` aparece na barra com o valor, e some ao zerar. Shell, lucernad e hello reais juntos.
- **Mais dois fluxos de usuário** com teclado/mouse virtuais, escolhidos pelo construtor entre os que hoje só passam por `qs ipc` (ex.: copiar um texto e colá-lo de volta pelo painel da área de transferência; abrir a central e ligar/desligar um bloco), conferindo o efeito, não só o painel aberto.

### Camada 2 — o job `hypr` (Hyprland de verdade)

- Job `hypr` no `ci.yml`, sem `container:`: carrega o vkms, acha o card, sobe `archlinux:latest` com `--device` só desse card (e o render node, se houver), instala os pacotes de `ci/packages/hypr.txt` (com cache do pacman como os outros jobs) e roda `ci/hypr.sh` como usuário comum. Artefatos (logs, capturas, `summary.md`) sempre. Meta de tempo: ≤ 5 min.
- Sobe a **sessão de verdade** pela base `session/hypr/hyprland.lua` (o caminho do `lucerna-session` sem systemd, com o supervisor), com o lucernad e o logind falso (`ci/logind-fake.py`) num D-Bus de sessão/sistema isolados.
- Roteiro com asserções:
  1. **Atalhos com Super pelo teclado virtual:** Super+Return abre o terminal; Super+2 vai à área 2; Super+Shift+1 move a janela; Super+Q fecha; Super sozinho abre o lançador. Sem o `settings.lua` (primeiro login), os atalhos da base funcionam; com um atalho editado gravado no `settings.lua`, a tecla editada age e a da base não.
  2. **Config Lua:** um erro numa camada do usuário vira notificação e a sessão segue.
  3. **Supervisor:** matar o `qs` → volta sozinho com o aviso; quedas seguidas → modo de segurança e por fim a tela de emergência; Ctrl+Alt+Delete com o `qs` morto chama a energia.
  4. **Bloqueio:** `Lock` do logind falso → tela de bloqueio desenhada antes do *delay inhibitor* ser solto (o `PrepareForSleep` também); `lucerna-session unlock` desbloqueia; o shell morto e reerguido volta bloqueado.
- Cada asserção numa tabela do `summary.md` (passo, esperado, veio), como a fumaça.

### Pendências

- Marcar o item "Testes ponta a ponta" do Marco 1; corrigir a frase "`lucerna-session` e supervisor sem teste automático" (já há 72 testes em `ci/tests/test_session.py`; faltava o Hyprland real).
- Registrar: camada 3 (comparação visual por tema, depois do greeter); abordagem B (migrar a fumaça para o Hyprland e aposentar o `hypr-fake.py`, quando o job `hypr` estiver estável); tornar o `hypr` obrigatório depois de algumas semanas verde (decisão do usuário).

## Não-objetivos

- Comparação visual de capturas (camada 3).
- Migrar a fumaça do sway (abordagem B).
- Hardware real, NVIDIA, tampa física, teclado físico (Marco 7).
- Greeter (Marco 2): o roteiro do `hypr` deve ser fácil de estender quando ele chegar.

## Anti-objetivos

- Testes instáveis que falham sem motivo (o `hypr` começa não obrigatório justamente para medir isso; espera por condição, nunca `sleep` fixo como único critério).
- Tocar o host do desenvolvedor: nada de carregar módulo, `/dev/dri`, D-Bus, sessão (KDE) ou `~/.config` reais da máquina do usuário. O job `hypr` roda **só no CI**; o `dev/ci.sh` não ganha o `hypr` local (decisão minha: rodar local exigiria o vkms no kernel do usuário). Se um dia precisar, um modo que usa a GPU do contêiner `lucerna-dev` pode vir depois.
- Deixar o CI obrigatório mais lento: a camada 1 cabe no tempo da fumaça atual mais ~1 min.

## Restrições

- CI em `archlinux:latest`; pacotes por job em `ci/packages/<job>.txt`; `ci/setup.sh`/`ci/run.sh`; `env -i`; avisos fora do `ci/tolerated.txt` reprovam.
- O contorno temporário do Qt 6.12.1 (branch `fix/qt-6.12.1`) entra antes; o job `hypr` usa o mesmo `tolerated.txt`.
- Português com acentos; padrão do repositório.

## Abordagens

- **(A) Dois jobs** — escolhida: a fumaça no sway ganha a camada 1; o `hypr` novo (vkms) faz a camada 2, fora dos obrigatórios no começo. O que já funciona não muda; custo: dois ambientes.
- (B) Tudo no Hyprland — anotada para depois: um ambiente igual à sessão real, mas reescreve 1088 linhas que funcionam e põe todo o CI na dependência do vkms do GitHub.
- (C) Camada 2 só local, no contêiner de teste — descartada depois de a sonda provar o Hyprland no CI: não barra nada sozinha.

## Decisões tomadas depois da checagem do construtor

- **Depende da branch `feat/hyprland-padrao`** (atalhos de janela e áreas na base, com `base: true` no `ShellShortcuts`), que entra antes. Os "atalhos da base" do passo 1 do `hypr` são os que ela põe em `session/hypr/hyprland.lua`. O **atalho editado** é gravado pelo caminho real do shell (`ShellShortcuts`/`InputState` → seção `binds` do `HyprFile`), acionado por IPC ou pela página de Atalhos, nunca escrito à mão no `settings.lua`. (minha decisão)
- **"Fora dos obrigatórios"** = o job aparece vermelho no PR quando falha, só não entra nos checks exigidos do ruleset. Sem `continue-on-error`: as falhas ficam visíveis para medir a instabilidade. (minha decisão)
- **O limite de +~1 min** na fumaça vale com o cache quente. Quando a revisão do SDK muda, a compilação do `lucerna-hello` pode passar disso uma vez, como já acontece com o lucernad. (minha decisão)

## Para o construtor

- Como organizar `ci/hypr.sh` (um script ou fases como a fumaça), o formato do `vkey.py`, o app de teste do lançador, quais dois fluxos extras da camada 1, e como reutilizar o código da fumaça (funções de passo/asserção) sem duplicar.
- Como subir a sessão sem systemd dentro do contêiner (o `lucerna-session` já tem o caminho do `supervise`), e quais variáveis de dados (`LUCERNA_DATA_DIR`, raízes falsas) apontam para a cópia do repositório.
- O cache do `lucerna-hello` (chave pela revisão do SDK).
