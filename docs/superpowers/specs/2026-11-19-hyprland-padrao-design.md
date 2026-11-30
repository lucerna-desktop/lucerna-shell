# Configuração padrão do Hyprland: os atalhos de janela na base

Data: 2026-11-19. Item do Marco 1 nas Pendências ("Configuração padrão do Hyprland para qualquer máquina").

## Intenção

A sessão Lucerna tem de ser usável em qualquer máquina mesmo quando o shell cai. A base da sessão (`session/hypr/hyprland.lua`) já cobre teclado, monitores, escala, ambiente do systemd, GPU híbrida/NVIDIA por detecção e o arquivo do usuário por cima. O que falta: os atalhos de janela e de áreas de trabalho só existem enquanto o `qs` está de pé (o shell os aplica pelo `InputState`). Com o shell morto, até o supervisor reerguê-lo, não dá para fechar janela, ir a outra área nem mover janelas.

## Objetivos

- A base registra os atalhos padrão de janela e de áreas: Super+Q (fechar), Super+F (tela cheia), Super+1..9 e Super+Shift+1..9 (ir à área, mover a janela para ela), Super+setas e Super+Shift+setas (foco, mover a janela), Super+botão esquerdo/direito do mouse (arrastar, redimensionar). Valem com o shell morto.
- Com o shell de pé, ele continua dono desses atalhos: o que o usuário editou nas Configurações → Atalhos substitui o padrão da base, pelo mesmo caminho que o terminal já usa (`base: true` no `ShellShortcuts`: `unbind` da tecla da base e `bind` da do usuário). Restaurar o padrão volta à tecla da base.
- Um teste garante que as teclas da base e os padrões `layered` do `ShellShortcuts` batem (mesma tecla, mesma ação), para as duas fontes não se separarem.
- Pendências: atualizar o texto do item (a frase "hoje só existe o `dev/hyprland.lua`" está desatualizada) e marcá-lo feito.

## Não-objetivos

- O pacote/instalação (Marco 6) e o teste em hardware real (Marco 7).
- Atalhos novos além dos padrões que o shell já tem.
- Mudar o `dev/hyprland.lua` (container, ALT).
- Mudar o terminal: o `lucerna-session open terminal` já lê o `apps.conf` e cai numa lista de terminais conhecidos; é uma fonte com recuo, não duas.

## Anti-objetivos

- O usuário perder um atalho editado (o da base voltar por cima do dele) depois de um reload do Hyprland ou de um reinício do shell.
- Uma tecla ficar com duas ações (a da base e a do shell) ao mesmo tempo.
- Fora da sessão Lucerna (Hyprland com o `hyprland.lua` da pessoa), nada muda: a base não é carregada lá.

## Restrições

- A base é só leitura e o shell nunca escreve nela nem no `~/.config/hypr/hyprland.lua`.
- O `~/.config/hypr/hyprland.lua` do usuário continua vencendo (carrega depois da base).
- Testes sem hardware, sem o D-Bus do host, sem a sessão real (KDE) e sem o `~/.config` real.

## Abordagens

- **(A) Os atalhos também na base, o shell os troca** — escolhida pelo usuário. Valem com o shell morto; custo: a tecla padrão escrita em dois lugares, com teste de paridade.
- (B) Só no shell, como hoje. Uma fonte só; com o shell caído, só os pânicos funcionam.

## Para o construtor

- Como declarar na base (lista em Lua no `session/hypr/hyprland.lua` ou um módulo em `session/hypr/lucerna/`), e como o teste de paridade lê os dois lados (ex.: o teste Lua de `session/hypr/tests/` ou um teste do `ci/` que extrai os dois).
- Conferir o caso do reload do Hyprland: a base registra de novo os padrões; o shell precisa reaplicar os editados (ver o que o `InputState` já faz no reload para o terminal) — teste.
- Conferir que o `SUPER_L` sozinho (lançador ao soltar) não é afetado pelos binds novos da base.
