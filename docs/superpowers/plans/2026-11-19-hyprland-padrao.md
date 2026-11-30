# Atalhos de janela na base do Hyprland — plano

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** a base da sessão registra os atalhos padrão de janela e de áreas, que valem com o shell morto; com o shell de pé, os editados nas Configurações os substituem.

**Architecture:** o shell já faz isso para o terminal: entradas `base: true` do `core/input/ShellShortcuts.qml` viram `unbind` da tecla da base mais `bind` da tecla do usuário, gravados na seção `binds` do `~/.config/lucerna/hypr/settings.lua` (que carrega depois da base e sobrevive a um reload do Hyprland). O plano estende `base: true` aos atalhos de janela/áreas e escreve os mesmos binds na base.

**Tech Stack:** Hyprland 0.56+ em Lua (`hl.bind`, `hl.dsp.*`), QML/JS (Quickshell), testes `tests/*.test.js` e `ci/tests/*.py`, `dev/ci.sh`.

**Spec:** `docs/superpowers/specs/2026-11-19-hyprland-padrao-design.md`

## Global Constraints

- A base (`session/hypr/hyprland.lua`) é só leitura; o shell nunca escreve nela nem no `~/.config/hypr/hyprland.lua`.
- Fora da sessão Lucerna (`layered` falso), nada muda: `baseUnbinds(false)` continua `[]`.
- Mod = `SUPER` (a base já tem a variável `mod`); o `dev/hyprland.lua` (ALT) não muda.
- Testes sem hardware, sem D-Bus do host, sem a sessão real, sem o `~/.config` real.
- Português com acentos; comentários no tom dos vizinhos.

## Review Focus

- Atalho editado que volta ao padrão depois de `hyprctl reload` ou de reiniciar o shell → o editado tem de valer (a seção `binds` do `settings.lua` tem o `unbind` da base).
- Tecla com duas ações (base + shell) → cada tecla da base tem `unbind` quando o shell a substitui, inclusive os binds de mouse (`bindm`).
- `SUPER_L` sozinho (lançador ao soltar) deixa de abrir com os binds novos da base → conferir que nenhum bind da base usa `SUPER_L`/release.
- Usuário que tirou a tecla de um atalho (lista vazia) → a da base não pode continuar valendo.
- Ação da base diferente da do shell para a mesma tecla (ex.: `movewindow` vs `swapwindow`) → o teste de paridade compara a ação (`lua` do `InputActions`), não só a tecla.

---

### Task 1: Os atalhos de janela e áreas na base, com paridade

**Files:**
- Modify: `session/hypr/hyprland.lua:91-93` (bloco de binds fixos)
- Modify: `core/input/ShellShortcuts.qml:53-73` (entradas `close`, `fullscreen`, `drag`, `resize`, e os geradores de áreas e setas)
- Test: `tests/basebinds.test.js` (novo; ler o arquivo pelo mesmo meio que o `tests/theme.test.js` usa para ler os JSON dos temas)
- Modify: `Lucerna — Pendências.md` (item "Configuração padrão do Hyprland para qualquer máquina", Marco 1)

**Interfaces:**
- Consumes: `ShellShortcuts.baseKeys()`, `ShellShortcuts.keyOf(k)`, `ShellShortcuts.defaultsFor(true)`; `InputActions` (o campo `lua` de cada ação: `close` → `hl.dsp.window.close()` etc.); `InputState.baseUnbinds(layered)`.
- Produces: na base, um bind por entrada `base: true` do `ShellShortcuts`, com a mesma tecla (`mod .. " + <trigger>"`) e a mesma expressão `lua` da ação.

- [ ] **Step 1: Write the failing test** `tests/basebinds.test.js`
  - `every base entry is bound in the base`: para cada entrada de `ShellShortcuts.defaultsFor(true)` com `base: true`, e cada tecla dela, o texto da base contém um `hl.bind` com a tecla (com `SUPER` no lugar do mod) e a expressão `lua` da ação do `InputActions` (para `terminal`, o `exec_cmd("lucerna-session open terminal")` que já existe).
  - `window and workspace entries are base`: os ids `close`, `fullscreen`, `drag`, `resize`, `workspace1..9`, `movetoworkspace1..9` (os prefixos que o gerador usa), e os de foco/mover nas 4 setas têm `base: true`.
  - `base has no lone super`: nenhum bind da base usa `SUPER_L` nem `release`.
  - `no base bind without a shell entry`: todo `hl.bind` com `mod` na base (fora os dois de pânico, que não usam `mod`) corresponde a uma entrada `base: true` — evita tecla sem `unbind`.
- [ ] **Step 2: Run** `dev/ci.sh unit` — Expected: FAIL nos três primeiros.
- [ ] **Step 3: Marcar `base: true`** nas entradas `close`, `fullscreen`, `drag`, `resize` e nos geradores de áreas (linha ~69) e de setas (linha ~73) do `ShellShortcuts.qml`. Atualizar o comentário que hoje fala só do terminal (`InputState.qml:125-130`).
- [ ] **Step 4: Escrever os binds na base**, depois do `mod + Return`, com um comentário dizendo que valem com o shell morto e que o shell os troca pelos editados (`unbind` na seção `binds`). Mesmas expressões `lua` do `InputActions`; os de mouse pelo equivalente do `bindm` na API Lua do Hyprland (ver como o `InputState`/`Input.bindLua` emite `drag`/`resize`).
- [ ] **Step 5: Run** `dev/ci.sh unit` e os testes Lua da base (`ci/tests/test_hypr_lua.py`, que roda `session/hypr/tests/`) — Expected: PASS.
- [ ] **Step 6: Teste do caminho de troca** em `tests/input.test.js` (ou onde o `baseUnbinds` já é testado): com `layered` verdadeiro e o `close` editado para `SUPER+W`, a seção `binds` gerada tem `unbind` de `SUPER + Q` e `bind` de `SUPER + W`; com a lista de teclas do `close` vazia, tem o `unbind` de `SUPER + Q` e nenhum bind dele; com `layered` falso, nenhum `unbind`. Run `dev/ci.sh unit` — PASS.
- [ ] **Step 7: Pendências** — reescrever o item do Marco 1: a base já cobria teclado, monitores, escala, ambiente e GPU; o que faltava eram os atalhos de janela/áreas, agora na base; marcar `- [x]` com "Feito na branch `feat/hyprland-padrao`: …". Adicionar à seção "Verificar com hardware e entrada reais": "com o `qs` morto (`pkill qs` numa sessão real), Super+Q/Super+1..9/Super+setas funcionam".
- [ ] **Step 8: Run** `dev/ci.sh lint`, `rules`, `unit`, `smoke` — Expected: todos passam.
- [ ] **Step 9: Commit** (um commit por assunto: base + shell + testes; Pendências).
