// Testes das funções de core/theme/ThemeManager com o tema padrão
// (catppuccin-mocha). O que muda na Config volta ao padrão no fim de cada caso.
function run(t) {
    const T = t.ThemeManager;
    const C = t.Config;

    t.test("theme: tokens do tema padrão", () => {
        t.eq(T.current, "catppuccin-mocha");
        t.eq(String(T.token("accent")), "#89b4fa");
        t.eq(String(T.token("nada")), "#ff00ff", "token que falta vira magenta");
        t.eq(String(T.colors.base), "#1e1e2e");
        t.eq([T.font.sans, T.font.normal, T.radius.large, T.spacing.large, T.barHeight], ["Rubik", 13, 22, 20, 44]);
    });

    t.test("theme: a escala interna multiplica as medidas", () => {
        try {
            t.eq([T.scale, T.px(34), T.spacing.normal, T.font.normal], [1, 34, 12, 13], "escala 1: os valores do tema");
            C.shellScale = 1.25;
            t.eq(T.scale, 1.25);
            t.eq([T.spacing.normal, T.font.normal, T.px(34)], [15, 16, 43]);
            t.eq([T.radius.large, T.barHeight, T.px(0), T.px(1)], [28, 55, 0, 1], "os outros tokens também; 0 e 1 ficam");
            C.scaleMode = "apps";
            t.eq(T.scale, 1.25 * 1.25, "no modo pelos apps, a escala dos apps entra junto");
        } finally {
            C.shellScale = 1;
            C.scaleMode = "monitor";
        }
        t.eq([T.scale, T.spacing.normal, T.font.normal], [1, 12, 13], "restaurado");
    });

    t.test("theme: a escala interna fica entre 0,5 e 3", () => {
        t.eq([T.clampScale(1.25), T.clampScale(0), T.clampScale(-2), T.clampScale(7), T.clampScale(NaN)], [1.25, 0.5, 0.5, 3, 1]);
        const apps = C.appsScale;
        try {
            C.shellScale = 0;
            t.eq([T.scale, T.px(34)], [0.5, 17], "um shellScale 0 não zera as medidas");
            C.shellScale = -1;
            t.eq(T.scale, 0.5, "nem um negativo");
            C.shellScale = 2;
            C.scaleMode = "apps";
            C.appsScale = 2;
            t.eq(T.scale, 3, "nem passa de 3");
        } finally {
            C.shellScale = 1;
            C.scaleMode = "monitor";
            C.appsScale = apps;
        }
        t.eq(T.scale, 1, "restaurado");
    });

    t.test("theme: o tamanho do shell pelas Configurações", () => {
        const S = t.SettingsState;
        try {
            t.check(S.shellScaleOptions.every(o => T.clampScale(o.value) === o.value), "as opções da página ficam dentro do limite");
            S.setShellScale(1.25);
            t.eq([C.shellScale, S.shellScale, T.scale, T.px(34)], [1.25, 1.25, 1.25, 43], "grava na Config e escala as medidas");
            S.setShellScale(0);
            t.eq(C.shellScale, 0.5, "um valor fora do limite não chega ao config.json");
            S.setShellScale(NaN);
            t.eq(C.shellScale, 1, "nem um que não é número");
        } finally {
            C.shellScale = 1;
        }
        t.eq(T.scale, 1, "restaurado");
    });

    t.test("theme: o eixo de peso da fonte variável", () => {
        t.eq([T.fontAxes(Font.Normal), T.fontAxes(Font.DemiBold), T.fontAxes(300)], [{ wght: 400 }, { wght: 600 }, { wght: 300 }]);
    });

    t.test("theme: cor com opacidade", () => {
        const c = T.alpha(Qt.rgba(1, 0, 0, 1), 0.5);
        t.near(c.a, 0.5, 0.01);
        t.near(c.r, 1, 0.01);
    });

    t.test("theme: contraste do texto sobre uma cor", () => {
        t.near(T.luminance(Qt.rgba(1, 1, 1, 1)), 1, 1e-9, "branco");
        t.near(T.luminance(Qt.rgba(0, 0, 0, 1)), 0, 1e-9, "preto");
        t.near(T.contrast(Qt.rgba(1, 1, 1, 1), Qt.rgba(0, 0, 0, 1)), 21, 1e-9, "o máximo, em qualquer ordem");
        t.near(T.contrast(Qt.rgba(0, 0, 0, 1), Qt.rgba(1, 1, 1, 1)), 21, 1e-9);
        // O aviso do latte: o texto claro dá ~2,3:1; o escuro, ~3,05:1 (o
        // mínimo para texto grande).
        t.near(T.contrast("#df8e1d", "#eff1f5"), 2.32, 0.01, "aviso do latte com o texto claro");
        t.near(T.contrast("#df8e1d", "#4c4f69"), 3.05, 0.01, "aviso do latte com o texto escuro");
    });

    // As cores de cada tema, lidas do próprio themes/<id>.json ({ dark, ...as
    // cores do JSON }) por um FileView que carrega na hora (blockLoading) e
    // passadas pelo T.parse, como o tema ativo. Trocar o Config.theme não
    // serve: o arquivo do tema ativo só recarrega depois do evento. Tema novo
    // em themes/: entra na lista.
    const ids = ["catppuccin-latte", "catppuccin-mocha", "decay-green", "dracula", "everforest", "gruvbox-dark", "kanagawa", "matte-black", "nord", "rose-pine-dawn", "rose-pine", "tokyo-night"];
    const themes = {};
    for (const id of ids) {
        const file = Qt.createQmlObject(`import Quickshell.Io; FileView { blockLoading: true; printErrors: false; path: ${JSON.stringify(`${T.directory}/${id}.json`)} }`, t.object());
        const d = T.parse(file.text());
        file.destroy();
        // Fora de um caso: o que falha quebra a suíte inteira.
        if (!Object.keys(d.colors ?? {}).length)
            throw new Error(`o JSON do tema ${id} não carregou`);
        themes[id] = Object.assign({ dark: d.dark ?? true }, d.colors);
    }

    t.test("theme: mistura de duas cores", () => {
        const a = Qt.rgba(1, 0, 0, 1);
        const b = Qt.rgba(0, 0, 1, 1);
        t.eq(String(T.mix(a, b, 0)), String(a), "0: a primeira");
        t.eq(String(T.mix(a, b, 1)), String(b), "1: a segunda");
        const half = T.mix(a, b, 0.5);
        t.near(half.r, 0.5, 0.01, "no meio");
        t.near(half.b, 0.5, 0.01);
    });

    t.test("theme: contêiner do destaque em todos os temas", () => {
        t.eq(Object.keys(themes).length, 12);
        for (const [id, x] of Object.entries(themes)) {
            for (const name of ["accent", "danger", "success", "warning"]) {
                const c = T.containerOf(x[name], x.base, x.text, x.dark);
                const on = T.onContainerOf(c, x.text, x.base);
                const where = `${id} ${name}: ${c} / ${on}`;
                t.check(T.contrast(on, c) >= 4.5, `${where}: texto ${T.contrast(on, c).toFixed(2)}`);
                // A tela desenha em 8 bits: o contraste vale também com a cor
                // arredondada para #rrggbb.
                t.check(T.contrast(String(on), String(c)) >= 4.5, `${where}: texto em 8 bits ${T.contrast(String(on), String(c)).toFixed(4)}`);
                t.check(T.contrast(c, x.raised) >= 1.2, `${where}: com o raised ${T.contrast(c, x.raised).toFixed(2)}`);
                if (x.dark)
                    t.check(T.luminance(c) < T.luminance(x[name]), `${where}: mais escuro que a cor`);
                else
                    t.check(T.luminance(c) > T.luminance(x[name]), `${where}: mais claro que a cor`);
            }
            // O contêiner que vale (o do JSON, quando o tema o define, como o
            // everforest): as mesmas exigências.
            const d = T.derivedColors({ dark: x.dark, colors: x });
            const at = `${id}: ${d.accentContainer} / ${d.accentContainerText}`;
            t.check(T.contrast(String(d.accentContainerText), String(d.accentContainer)) >= 4.5, `${at}: texto no contêiner do tema`);
            t.check(T.contrast(String(d.accentContainer), x.raised) >= 1.2, `${at}: com o raised`);
        }
    });

    t.test("theme: ícone e hover sobre o contêiner", () => {
        for (const [id, x] of Object.entries(themes)) {
            const d = T.derivedColors({ dark: x.dark, colors: x });
            const where = `${id}: ${d.accentIcon} / ${d.accentContainer}`;
            t.check(T.contrast(String(d.accentIcon), String(d.accentContainer)) >= 3, `${where}: ícone ${T.contrast(String(d.accentIcon), String(d.accentContainer)).toFixed(2)}`);
            // O ícone do Tile ligado, no círculo (o base a 10% sobre o
            // contêiner, composto como a tela desenha).
            const circle = Qt.tint(d.accentContainer, T.alpha(x.base, 0.1));
            t.check(T.contrast(String(d.accentIcon), String(circle)) >= 3, `${where}: ícone no círculo do Tile ${T.contrast(String(d.accentIcon), String(circle)).toFixed(2)}`);
            for (const name of ["accent", "danger", "success", "warning"]) {
                const c = T.containerOf(x[name], x.base, x.text, x.dark);
                const on = T.onContainerOf(c, x.text, x.base);
                const icon = T.iconOn(x[name], c, x.dark);
                const at = `${id} ${name}`;
                t.check(T.contrast(String(icon), String(c)) >= 3, `${at}: ícone ${icon} ${T.contrast(String(icon), String(c)).toFixed(2)}`);
                // O véu do Clickable ativo é o base a 8% (hover), 12%
                // (pressão) e 16% (onda), composto por cima do contêiner pela
                // opacidade: o texto continua a 4,5:1.
                for (const veil of [0.08, 0.12, 0.16]) {
                    const lit = Qt.tint(c, T.alpha(x.base, veil));
                    t.check(T.contrast(String(on), String(lit)) >= 4.5, `${at}: texto com o véu ${veil} ${T.contrast(String(on), String(lit)).toFixed(2)}`);
                }
                t.check(T.contrast(String(on), String(c)) >= 4.5, `${at}: texto no contêiner`);
            }
        }
    });

    t.test("theme: o cartão da bateria preenchido na cor do estado", () => {
        for (const [id, x] of Object.entries(themes)) {
            const d = T.derivedColors({ dark: x.dark, colors: x });
            // O cartão é o trilho; o preenchimento, a cor do estado pelo
            // stateFillOf (o destaque é o accentFill), a 3:1 do trilho.
            for (const name of ["accent", "danger", "success", "warning"]) {
                const fill = T.stateFillOf(name, Object.assign({}, x, d));
                const at = `${id} ${name}: ${fill} / ${d.track}`;
                t.check(T.contrast(String(fill), String(d.track)) >= 3, `${at} ${T.contrast(String(fill), String(d.track)).toFixed(2)}`);
            }
        }
    });

    t.test("theme: o ícone sobre um fundo", () => {
        t.eq(String(T.iconOn("#89b4fa", "#1e1e2e", true)), "#89b4fa", "a cor pura, quando passa");
        const lighter = T.iconOn("#45475a", "#313244", true);
        t.check(T.luminance(lighter) > T.luminance("#45475a") && T.contrast(lighter, "#313244") >= 3, `no escuro, clareia: ${lighter}`);
        const darker = T.iconOn("#dddddd", "#eeeeee", false);
        t.check(T.luminance(darker) < T.luminance("#dddddd") && T.contrast(darker, "#eeeeee") >= 3, `no claro, escurece: ${darker}`);
        const other = T.iconOn("#d0d0d0", "#e0e0e0", true);
        t.check(T.luminance(other) < T.luminance("#d0d0d0") && T.contrast(other, "#e0e0e0") >= 3, `sem o branco passar, o outro lado: ${other}`);
    });

    t.test("theme: o texto sobre o contêiner", () => {
        const text = "#cdd6f4";
        const base = "#1e1e2e";
        t.eq(String(T.onContainerOf("#1e1e2e", text, base)), text, "o texto do tema, quando passa");
        const on = T.onContainerOf("#a0a0a0", text, base);
        t.check(T.contrast(on, "#a0a0a0") >= 4.5, `senão, o que der mais contraste: ${on}`);
        t.eq(String(T.containerOf("#202030", base, "#202030", true)), base, "sem mistura que passe (cor e texto quase iguais ao base), o próprio base");
    });

    t.test("theme: preenchimento das barras", () => {
        for (const [id, x] of Object.entries(themes)) {
            const fill = T.fillOf(x.accent, x.surface, x.track);
            t.check(T.contrast(fill, x.track) >= 3, `${id}: preenchimento ${fill} ${T.contrast(fill, x.track).toFixed(2)}`);
            const danger = T.fillOf(x.danger, x.surface, x.track);
            t.check(T.contrast(danger, x.track) >= 3, `${id}: perigo ${danger} ${T.contrast(danger, x.track).toFixed(2)}`);
            t.check(T.contrast(String(fill), x.track) >= 3 && T.contrast(String(danger), x.track) >= 3, `${id}: em 8 bits`);
        }
        // Um trilho cinza-médio (tema do usuário), com a cor igual a ele: o
        // preenchimento vai até o preto ou o branco se precisar.
        for (const gray of ["#5a5a5a", "#767676", "#777777", "#8a8a8a"]) {
            const fill = T.fillOf(gray, gray, gray);
            t.check(T.contrast(String(fill), gray) >= 3, `trilho ${gray}: ${fill} ${T.contrast(String(fill), gray).toFixed(2)}`);
        }
        t.eq(String(T.fillOf("#89b4fa", "#313244", "#45475a")), String(T.mix("#89b4fa", "#313244", 0.15)), "o destaque levemente misturado ao surface");
    });

    t.test("theme: a barra de porcentagem em todos os temas", () => {
        const c3 = (a, b) => T.contrast(String(a), String(b));
        for (const [id, x] of Object.entries(themes)) {
            const d = T.derivedColors({ dark: x.dark, colors: x });
            const where = (what, a, b) => `${id} ${what}: ${a} / ${b} ${c3(a, b).toFixed(2)}`;
            // Tudo em 8 bits, como a tela desenha.
            t.check(c3(d.accentFill, d.track) >= 3, where("preenchimento", d.accentFill, d.track));
            // O mudo: 3:1 do trilho no escuro; no claro, só 1,5:1 (mais leve
            // que a barra ativa e que o próprio textFaint).
            t.check(c3(d.mutedFill, d.track) >= (x.dark ? 3 : 1.5), where("preenchimento do mudo", d.mutedFill, d.track));
            if (!x.dark)
                t.check(T.luminance(String(d.mutedFill)) > T.luminance(x.textFaint), `${id}: o mudo mais leve que o textFaint ${d.mutedFill}`);
            t.check(c3(d.fillIcon, d.accentFill) >= 3, where("ícone sobre o preenchimento", d.fillIcon, d.accentFill));
            t.check(c3(d.mutedFillIcon, d.mutedFill) >= 3.5, where("mudo sobre o cinza", d.mutedFillIcon, d.mutedFill));
            // O ícone do mudo continua vermelho: o canal vermelho manda.
            const [r, g, b] = [1, 3, 5].map(i => parseInt(String(d.mutedFillIcon).slice(i, i + 2), 16));
            t.check(r > g && r > b, `${id}: mudo ainda vermelho ${d.mutedFillIcon}`);
            // O cinza do mudo é um cinza: sem o tom do destaque.
            const gray = x.dark ? T.fillOf(x.textFaint, x.surface, d.track) : T.softFillOf(d.track, x.textFaint, 1.5);
            t.eq(String(d.mutedFill), String(gray), `${id}: o cinza do mudo vem do textFaint`);
        }
    });

    t.test("theme: o ícone com o mínimo de mistura", () => {
        t.eq(String(T.nearestOn("#f38ba8", "#45475a", 3)), "#f38ba8", "a cor pura, quando passa");
        // O perigo do tokyo-night sobre o cinza do mudo dele: escurece; o
        // iconOn, no escuro, o clarearia até quase o branco.
        const gray = "#898fac";
        const near = T.nearestOn("#f7768e", gray, 3);
        t.check(T.luminance(near) < T.luminance("#f7768e") && T.contrast(near, gray) >= 3, `escurece: ${near}`);
        t.check(T.luminance(T.iconOn("#f7768e", gray, true)) > T.luminance("#f7768e"), "o iconOn clareia");
        // Sobre um fundo escuro, clareia.
        const light = T.nearestOn("#404040", "#202020", 3);
        t.check(T.luminance(light) > T.luminance("#404040") && T.contrast(light, "#202020") >= 3, `clareia: ${light}`);
        t.eq(T.towardContrast("#777777", "#777777", [], 3), null, "sem extremo para onde ir: null");
        t.eq(String(T.nearestOn("#777777", "#777777", 3)), String(T.towardContrast("#777777", "#777777", [Qt.rgba(0, 0, 0, 1)], 3)), "o cinza médio vai ao extremo que contrasta mais");
    });

    t.test("theme: o preenchimento leve e o texto apagado", () => {
        const soft = T.softFillOf("#ccd0da", "#8c8fa1", 1.5);
        t.check(T.contrast(soft, "#ccd0da") >= 1.5 && T.luminance(soft) > T.luminance("#8c8fa1"), `o trilho rumo ao ink só até 1,5:1: ${soft}`);
        t.eq(String(T.softFillOf("#808080", "#808080", 1.5)), String(Qt.color("#808080")), "nenhuma mistura passa: o ink");
        const dim = T.dimmedOn("#ffffff", "#000000");
        t.check(T.contrast(dim, "#000000") >= 4.5 && T.luminance(dim) < 1, `apaga até o 4,5:1: ${dim}`);
        t.eq(String(T.dimmedOn("#777777", "#808080")), String(Qt.color("#777777")), "sem folga: o próprio fg");
    });

    // O título e a descrição da linha desativada das Configurações (o
    // dimColor do SettingRow): o textMuted apagado rumo ao raised, ainda a
    // 4,5:1 dele. No everforest e no rose-pine-dawn o próprio textMuted já
    // fica abaixo disso (pendência da paleta deles): a linha fica nele.
    t.test("theme: a linha desativada em cada tema", () => {
        const short = [];
        const dimmer = [];
        for (const [id, x] of Object.entries(themes)) {
            const dim = T.dimmedOn(x.textMuted, x.raised);
            const muted = T.contrast(x.textMuted, x.raised);
            if (muted < 4.5) {
                short.push(id);
                t.eq(String(dim), String(Qt.color(x.textMuted)), `${id}: sem folga, o próprio textMuted`);
                continue;
            }
            const c = T.contrast(String(dim), x.raised);
            t.check(c >= 4.5, `${id}: ${dim} a ${c.toFixed(2)}:1 do raised`);
            // Sem folga para um passo de 5% (o latte e o rose-pine), o
            // próprio textMuted.
            t.check(c <= muted, `${id}: nunca mais forte que o textMuted (${c.toFixed(2)} <= ${muted.toFixed(2)})`);
            if (c < muted)
                dimmer.push(id);
        }
        t.check(dimmer.includes("catppuccin-mocha"), `com folga, apaga de verdade: ${dimmer}`);
        t.eq(short, ["everforest", "rose-pine-dawn"], "os temas com o textMuted abaixo de 4,5:1");
    });

    t.test("theme: tokens do contêiner do tema padrão", () => {
        const x = themes["catppuccin-mocha"];
        const c = T.containerOf(x.accent, x.base, x.text, true);
        t.eq(String(T.colors.accentContainer), String(c));
        t.eq(String(T.colors.accentContainerText), String(T.onContainerOf(c, x.text, x.base)));
        t.eq(String(T.colors.accentFill), String(T.fillOf(x.accent, x.surface, x.track)));
        t.eq(String(T.container(T.colors.danger)), String(T.containerOf(x.danger, x.base, x.text, true)), "atalho com o tema ativo");
        t.eq(String(T.onContainer(T.colors.danger)), String(T.onContainerOf(T.container(T.colors.danger), x.text, x.base)));
        t.eq(String(T.colors.accentIcon), String(T.iconOn(x.accent, c, true)));
        t.eq(String(T.containerIcon(T.colors.danger)), String(T.iconOn(x.danger, T.container(T.colors.danger), true)), "o ícone do estado com o tema ativo");
        const level = T.levelColorsOf(x, x.track, T.colors.accentFill, true);
        t.eq([T.colors.mutedFill, T.colors.fillIcon, T.colors.mutedFillIcon].map(String), [level.mutedFill, level.fillIcon, level.mutedFillIcon].map(String), "as cores da barra");
        t.eq(String(T.stateFill("accent")), String(T.colors.accentFill), "o destaque do cartão da bateria: o accentFill");
        t.eq(String(T.stateFill("danger")), String(T.fillOf(x.danger, x.surface, x.track)), "o erro pelo fillOf");
        t.eq(String(T.stateFill("nada")), String(T.colors.accentFill), "estado desconhecido: o destaque");
    });

    t.test("theme: sobrescrita pelo JSON", () => {
        const x = themes["catppuccin-mocha"];
        const own = T.derivedColors({ dark: true, colors: Object.assign({}, x, { accentContainer: "#3a3f5a" }) });
        t.eq(String(own.accentContainer), "#3a3f5a", "o contêiner do tema");
        t.check(T.contrast(own.accentContainerText, own.accentContainer) >= 4.5, `o texto calculado: ${own.accentContainerText}`);
        t.eq(String(own.track), x.track);
        const all = T.derivedColors({ dark: true, colors: Object.assign({}, x, { accentContainer: "#3a3f5a", accentContainerText: "#ffffff", accentFill: "#ff0000" }) });
        t.eq([String(all.accentContainerText), String(all.accentFill)], ["#ffffff", "#ff0000"], "os três podem vir do JSON");
        const old = T.derivedColors({ dark: true, colors: Object.assign({}, x, { onAccentContainer: "#fefefe" }) });
        t.eq(String(old.accentContainerText), "#fefefe", "o nome antigo (onAccentContainer) ainda vale no JSON");
        const both = T.derivedColors({ dark: true, colors: Object.assign({}, x, { onAccentContainer: "#fefefe", accentContainerText: "#ffffff" }) });
        t.eq(String(both.accentContainerText), "#ffffff", "com os dois, vence o nome novo");
        t.eq(String(T.derivedColors({ dark: true, colors: Object.assign({}, x, { accentIcon: "#00ff00" }) }).accentIcon), "#00ff00", "e o ícone também");
        const bar = T.derivedColors({ dark: true, colors: Object.assign({}, x, { mutedFill: "#808080", fillIcon: "#010101", mutedFillIcon: "#030303" }) });
        t.eq([bar.mutedFill, bar.fillIcon, bar.mutedFillIcon].map(String), ["#808080", "#010101", "#030303"], "e as cores da barra");
        const gray = T.derivedColors({ dark: true, colors: Object.assign({}, x, { mutedFill: "#808080" }) });
        t.eq(String(gray.mutedFillIcon), String(T.nearestOn(x.danger, "#808080", 3.5)), "o ícone do mudo calculado sobre o cinza do JSON");
        const light = T.derivedColors({ dark: false, colors: { raised: "#eeeeee", border: "#bbbbbb" } });
        t.eq(String(light.track), "#bbbbbb", "sem track: border no claro");
        t.eq(String(T.derivedColors({ colors: { raised: "#eeeeee", border: "#bbbbbb" } }).track), "#eeeeee", "e raised no escuro");
    });

    t.test("theme: JSON do tema", () => {
        t.eq(T.parse(""), {});
        t.eq(T.parse('{"a": 1}'), { a: 1 });
        t.eq(T.parse("{x"), {}, "JSON inválido vira objeto vazio");
    });

    t.test("theme: caminhos relativos a themes/", () => {
        t.eq(T.resolvePath(""), "");
        t.eq(T.resolvePath("/abs/a.jpg"), "/abs/a.jpg");
        t.eq(T.resolvePath("wallpapers/a.jpg"), `${T.directory}/wallpapers/a.jpg`);
        const home = T.resolvePath("~/a.jpg");
        t.check(home.endsWith("/a.jpg") && !home.startsWith("~"), home);
    });

    t.test("theme: campo wallpaper do tema", () => {
        t.eq(T.normalizeWallpaper("wallpapers/a.jpg"), { static: `${T.directory}/wallpapers/a.jpg`, shader: "" });
        t.eq(T.normalizeWallpaper(null), { static: "", shader: "" });
        t.eq(T.normalizeWallpaper({ static: "a.jpg", shader: "shaders/b.qsb" }), { static: `${T.directory}/a.jpg`, shader: `${T.directory}/shaders/b.qsb` });
    });

    t.test("theme: vidro nos painéis e nos cartões", () => {
        const c = Qt.rgba(0, 0, 0, 1);
        t.near(T.glass(c, 0).a, 0.85, 0.01, "painel com a transparência do tema");
        t.near(T.glass(c, 1).a, 0.45, 0.01, "cartão");
        T.setTransparency("enabled", false);
        t.check(T.transparency.customized, "ajuste do usuário");
        t.near(T.glass(c, 0).a, 1, 0.01, "sem transparência, a cor passa igual");
        T.resetGlass();
        t.check(!T.transparency.customized, "restaurado");
    });

    t.test("theme: desfoque ajustado pelo usuário", () => {
        t.eq([T.blur.size, T.blur.passes], [8, 2]);
        T.setBlur("size", 10);
        t.eq(T.blur.size, 10);
        t.check(T.blur.customized, "ajuste do usuário");
        T.resetGlass();
        t.eq(T.blur.size, 8);
    });

    t.test("theme: nível do desfoque, do tema e do usuário", () => {
        try {
            t.eq([T.blur.mode, T.blur.enabled], ["performance", true], "padrão");
            T.setBlurMode("full");
            t.eq([T.blur.mode, T.blur.customized], ["full", true]);
            T.setBlurMode("off");
            t.eq([T.blur.mode, T.blur.enabled], ["off", false]);
            T.setBlurMode("performance");
            t.eq([T.blur.mode, T.blur.customized, C.blurOverride], ["performance", false, null], "o nível do tema não é ajuste");
            T.setBlur("size", 10);
            T.setBlurMode("full");
            T.setBlurMode("performance");
            t.eq(C.blurOverride, { size: 10 }, "volta ao do tema sem perder o size");
        } finally {
            T.resetGlass();
        }
    });

    t.test("theme: o enabled antigo vira o nível desligado", () => {
        t.eq(T.modeFrom({ enabled: false, size: 10 }, {}), "off");
        t.eq(T.modeFrom({ enabled: true }, { blurMode: "full" }), "full");
        t.eq(T.modeFrom({}, { blur: false }), "off");
        t.eq(T.modeFrom({ mode: "full", enabled: false }, {}), "full", "o mode novo vence");
        t.eq(T.modeFrom({ mode: "xray" }, { blurMode: "nada" }), "performance", "valores desconhecidos caem no padrão");
        t.eq(T.modeFrom({}, {}), "performance");
        try {
            C.blurOverride = { enabled: false, size: 10 };
            t.eq([T.blur.mode, T.blur.enabled, T.blur.size], ["off", false, 10], "config antigo");
            T.setBlurMode("full");
            t.eq([C.blurOverride.mode, C.blurOverride.size, T.blur.enabled], ["full", 10, true], "o nível novo não perde o size");
        } finally {
            T.resetGlass();
        }
    });

    t.test("theme: nível desconhecido não muda nada", () => {
        try {
            T.setBlurMode("full");
            T.setBlurMode("xray");
            T.setBlurMode("");
            t.eq(T.blur.mode, "full");
        } finally {
            T.resetGlass();
        }
    });

    t.test("theme: modo leve encurta as animações e tira o vidro", () => {
        t.eq(T.anim.normal, 400);
        T.lightMode = true;
        t.eq(T.anim.normal, 240);
        t.check(!T.transparency.enabled, "sem transparência no modo leve");
        T.lightMode = false;
        t.eq(T.anim.normal, 400);
    });

    t.test("theme: papel de parede do tema e a escolha do usuário", () => {
        const own = T.wallpaperFor(T.current);
        t.eq([own.kind, own.custom], ["theme", false]);
        t.check(own.static.endsWith("/themes/wallpapers/catppuccin-mocha.jpg"), own.static);
        t.check(own.shader.endsWith("/themes/shaders/aurora.qsb"), own.shader);
        C.themeWallpapers = { "catppuccin-mocha": { kind: "theme-image" } };
        t.eq([T.wallpaperFor(T.current).shader, T.wallpaperFor(T.current).custom], ["", true]);
        C.themeWallpapers = { "catppuccin-mocha": { kind: "effect", effect: "neve" } };
        t.eq(T.wallpaperFor(T.current).kind, "effect");
        C.themeWallpapers = { "catppuccin-mocha": { kind: "image", image: "/tmp/x.jpg" } };
        t.eq(T.wallpaperFor(T.current).static, "/tmp/x.jpg");
        C.videoVariants = { "/v.mp4": { "1920x1080-c-30": { poster: "/p.jpg" } } };
        C.themeWallpapers = { "catppuccin-mocha": { kind: "video", source: "/v.mp4" } };
        const video = T.wallpaperFor(T.current);
        t.eq([video.kind, video.static, video.source], ["video", "/p.jpg", "/v.mp4"]);
        C.themeWallpapers = {};
        C.videoVariants = {};
    });

    // Por último: trocar de tema anima as cores, e os casos acima leem cores.
    t.test("theme: lista de temas e troca de tema", () => {
        T.rebuildList();
        t.check(Array.isArray(T.themes), "themes é uma lista");
        T.apply("nord");
        t.eq(T.current, "nord");
        T.apply("catppuccin-mocha");
        t.eq(T.current, "catppuccin-mocha");
    });
}
