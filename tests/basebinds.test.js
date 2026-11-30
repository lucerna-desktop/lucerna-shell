// A paridade entre a base do Hyprland (session/hypr/hyprland.lua, que vale
// com o shell morto) e os atalhos do shell com `base: true`: a mesma tecla e
// a mesma ação, para as duas fontes não se separarem. A base é lida como
// texto por um FileView que carrega na hora (como os JSON dos temas).
function run(t) {
    const S = t.ShellShortcuts;
    const file = Qt.createQmlObject('import Quickshell; import Quickshell.Io; FileView { blockLoading: true; printErrors: false; path: Quickshell.shellPath("session/hypr/hyprland.lua") }', t.object());
    const text = file.text();
    file.destroy();
    // Fora de um caso: o que falha quebra a suíte inteira.
    if (!text.includes("hl.bind("))
        throw new Error("a base do Hyprland não carregou");

    // As linhas da base com o mod (os dois de pânico, Ctrl+Alt, ficam de fora).
    const baseLines = text.split("\n").map(l => l.trim()).filter(l => l.startsWith("hl.bind(mod .. "));

    // O bind que o shell gera para a tecla padrão, com o `mod` da base no
    // lugar do mod: hl.bind("SUPER + q", …) → hl.bind(mod .. " + q", …).
    function expected(entry, k) {
        const bind = t.InputState.bindFor({ trigger: k.trigger, mods: S.normalizeMods(k.mods), release: k.release ?? false, action: { id: entry.id } });
        return t.Input.bindLua([bind]).replace(`hl.bind("${S.mod} + `, 'hl.bind(mod .. " + ');
    }

    const baseEntries = S.defaultsFor(true).filter(d => d.base);

    t.test("basebinds: cada atalho com base está na base, com a mesma ação", () => {
        for (const entry of baseEntries) {
            for (const k of entry.keys)
                t.check(baseLines.includes(expected(entry, k)), `${entry.id}: falta ${expected(entry, k)}`);
        }
    });

    t.test("basebinds: os atalhos de janela e de áreas têm base", () => {
        const ids = ["terminal", "close", "fullscreen", "drag", "resize"];
        for (let n = 1; n <= 9; n++)
            ids.push(`workspace-${n}`, `move-to-${n}`);
        for (const d of ["left", "right", "up", "down"])
            ids.push(`focus-${d}`, `move-${d}`);
        for (const id of ids)
            t.check(baseEntries.some(e => e.id === id), `${id} sem base`);
    });

    // O lançador abre ao soltar o Super sozinho: um bind da base no SUPER_L
    // ou de soltar brigaria com ele.
    t.test("basebinds: a base não usa o Super sozinho", () => {
        t.check(!/SUPER_L|release/.test(baseLines.join("\n")), "SUPER_L ou release na base");
    });

    // Uma tecla da base sem atalho do shell nunca sairia (sem unbind): ficaria
    // com duas ações quando o usuário a desse a outro atalho.
    t.test("basebinds: nenhum bind da base sem um atalho do shell", () => {
        const all = [].concat(...baseEntries.map(e => e.keys.map(k => expected(e, k))));
        t.eq(baseLines.filter(l => !all.includes(l)), []);
    });
}
