import QtQuick
import QtTest
import "../../shell/modules/launcher/launcher.js" as L
import "../../shell/modules/launcher/providers/registry.js" as R

TestCase {
    name: "Launcher"

    readonly property real day: 24 * 3600 * 1000

    // A ctx like Launcher.qml builds, recording side effects.
    function fakeCtx(extra) {
        const c = {
            apps: [],
            windows: [],
            unicode: [],
            binds: [],
            frecency: ({}),
            now: 1000 * day,
            home: "/home/u",
            shell: "/bin/fish",
            terminal: ["wezterm", "-e"],
            log: [],
            delivered: null,
            runs: [],
            deliver: items => c.delivered = items,
            run: (key, argv, cb) => c.runs.push({
                    key: key,
                    argv: argv,
                    cb: cb
                }),
            exec: argv => c.log.push(["exec", argv]),
            copy: t => c.log.push(["copy", t]),
            launched: id => c.log.push(["launched", id]),
            focusWindow: id => c.log.push(["focus", id])
        };
        return Object.assign(c, extra || {});
    }

    function app(id, name, extra) {
        return Object.assign({
            id: id,
            name: name,
            genericName: "",
            comment: "",
            keywords: [],
            icon: id,
            noDisplay: false,
            runInTerminal: false,
            command: [id],
            actions: [],
            executed: 0,
            execute: function () {
                this.executed++;
            }
        }, extra || {});
    }

    // --- fuzzy / frecency / rank ---

    function test_fuzzy() {
        verify(L.fuzzy("fire", "Firefox") > L.fuzzy("fire", "Wildfire"), "prefix beats inner substring");
        verify(L.fuzzy("ff", "Firefox") >= 0, "subsequence matches");
        compare(L.fuzzy("xyz", "Firefox"), -1);
        verify(L.fuzzy("fx", "Firefox") < L.fuzzy("fi", "Firefox"), "contiguous beats gaps");
        verify(L.fuzzy("code", "Visual Studio Code") > L.fuzzy("code", "Barcodes"), "word start beats mid-word");
        compare(L.fuzzy("", "x"), 0);
        verify(L.fuzzy("smile", "grinning face with smiling eyes") >= 0, "across words");
    }

    function test_frecency_decays_and_bump_prunes() {
        const now = 100 * day;
        compare(L.frecency(null, now), 0);
        compare(L.frecency({
            count: 4,
            last: now
        }, now), 4);
        fuzzyCompare(L.frecency({
            count: 4,
            last: now - 14 * day
        }, now), 2, 1e-9);
        let m = L.bump({}, "a", now);
        m = L.bump(m, "a", now + 1);
        compare(m.a, {
            count: 2,
            last: now + 1
        });
        for (let i = 0; i < 320; i++)
            m = L.bump(m, "x" + i, now);
        compare(Object.keys(m).length, 300);
        verify(m.a !== undefined, "the most used entry survives pruning");
    }

    function test_rank() {
        const items = [
            {
                id: "a",
                title: "Alacritty"
            },
            {
                id: "b",
                title: "Blender"
            },
            {
                id: "c",
                title: "Calculator"
            }
        ];
        const now = 10 * day;
        const freq = {
            c: {
                count: 5,
                last: now
            }
        };
        const f = it => [it.title];
        compare(L.rank(items, "", f, freq, now).map(i => i.id), ["c", "a", "b"], "empty query: frecency, then title");
        compare(L.rank(items, "l", f, null, now).map(i => i.id).sort(), ["a", "b", "c"]);
        compare(L.rank(items, "bl", f, null, now).map(i => i.id), ["b"]);
        compare(L.rank(items, "", f, null, now, 2).length, 2, "limit");
        // Frecency lifts an equal-quality match.
        const two = [
            {
                id: "x",
                title: "term one"
            },
            {
                id: "y",
                title: "term two"
            }
        ];
        compare(L.rank(two, "term", f, {
            y: {
                count: 3,
                last: now
            }
        }, now)[0].id, "y");
    }

    // --- routing ---

    function test_looks_like_math() {
        for (const yes of ["2+2", "(3 * 4) / 7", "2^10", "sqrt(2)*3", "10%", "5!", "1.5 * 2"])
            verify(L.looksLikeMath(yes), yes);
        for (const no of ["firefox", "1password", "2023", "-5", "", "+", "vlc 3"])
            verify(!L.looksLikeMath(no), no);
    }

    function test_route() {
        const ps = R.list;
        const r = q => {
            const x = L.route(q, ps);
            return [x.provider.name, x.query];
        };
        compare(r("fire"), ["apps", "fire"]);
        compare(r(""), ["apps", ""]);
        compare(r(">ls -la"), ["run", "ls -la"]);
        compare(r("= 2+2"), ["calc", "2+2"]);
        compare(r("2+2"), ["calc", "2+2"]);
        compare(r("!term"), ["windows", "term"]);
        compare(r("~ neoshell"), ["files", "neoshell"]);
        compare(r("/etc"), ["files", "etc"]);
        compare(r(":smile"), ["unicode", "smile"]);
        compare(r("?screenshot"), ["keys", "screenshot"]);
        compare(L.byName(ps, "keys").prefix[0], "?");
        compare(L.byName(ps, "nope"), null);
        // Every provider has the registry shape.
        for (const p of ps) {
            verify(typeof p.name === "string" && p.prefix.length > 0 && typeof p.query === "function" && typeof p.activate === "function", p.name);
        }
    }

    // --- results store ---

    function test_results_drop_stale_generations() {
        let s = L.results();
        s = L.begin(s);
        const g1 = s.gen;
        s = L.begin(s);
        const g2 = s.gen;
        verify(s.pending);
        s = L.deliver(s, g1, ["stale"]);
        compare(s.items, [], "stale delivery dropped");
        verify(s.pending);
        s = L.deliver(s, g2, ["fresh"]);
        compare(s.items, ["fresh"]);
        verify(!s.pending);
        compare(L.begin(s, true).items, ["fresh"], "same provider keeps items until new ones arrive");
        compare(L.begin(s, false).items, [], "provider change clears at once");
        compare(L.clamp(5, 3), 2);
        compare(L.clamp(-1, 3), 0);
        compare(L.clamp(2, 0), 0);
    }

    // --- providers ---

    function test_apps_provider() {
        const fx = app("firefox", "Firefox", {
            genericName: "Web Browser",
            actions: [
                {
                    id: "new-private",
                    name: "New Private Window",
                    icon: "",
                    ran: 0,
                    execute: function () {
                        this.ran++;
                    }
                }
            ]
        });
        const htop = app("htop", "Htop", {
            runInTerminal: true,
            command: ["htop"]
        });
        const hidden = app("hidden", "Firefox Helper", {
            noDisplay: true
        });
        const ctx = fakeCtx({
            apps: [fx, htop, hidden]
        });
        const p = L.byName(R.list, "apps");
        const res = p.query("browser", ctx);
        compare(res.map(i => i.id), ["firefox"], "generic name matches; NoDisplay hidden");
        p.activate(res[0], {}, ctx);
        compare(fx.executed, 1);
        compare(ctx.log[0], ["launched", "firefox"]);
        p.activate(p.query("htop", ctx)[0], {}, ctx);
        compare(ctx.log[2], ["exec", ["wezterm", "-e", "htop"]], "terminal apps run in $TERMINAL");
        const acts = p.actions(res[0], ctx);
        compare(acts.length, 1);
        compare(acts[0].title, "New Private Window");
        compare(acts[0].icon, "firefox", "action falls back to the app icon");
        p.activate(acts[0], {}, ctx);
        compare(fx.actions[0].ran, 1);
        compare(ctx.log[3], ["launched", "firefox"], "an action counts for its app");
    }

    function test_run_provider() {
        const ctx = fakeCtx();
        const p = L.byName(R.list, "run");
        compare(p.query("", ctx), []);
        const it = p.query("true", ctx)[0];
        p.activate(it, {
            ctrl: false
        }, ctx);
        p.activate(it, {
            ctrl: true
        }, ctx);
        compare(ctx.log, [["exec", ["/bin/fish", "-lc", "true"]], ["exec", ["wezterm", "-e", "/bin/fish", "-lc", "true"]]]);
    }

    function test_calc_provider_is_async() {
        const ctx = fakeCtx();
        const p = L.byName(R.list, "calc");
        compare(p.query("2+2", ctx), null);
        compare(ctx.runs[0].argv, ["qalc", "-t", "2+2"]);
        ctx.runs[0].cb("4\n");
        compare(ctx.delivered[0].title, "4");
        p.activate(ctx.delivered[0], {}, ctx);
        compare(ctx.log, [["copy", "4"]]);
    }

    function test_windows_provider() {
        const ctx = fakeCtx({
            windows: [
                {
                    id: 7,
                    title: "nvim ~/notes",
                    app_id: "wezterm"
                },
                {
                    id: 9,
                    title: "Mozilla Firefox",
                    app_id: "firefox"
                }
            ]
        });
        const p = L.byName(R.list, "windows");
        compare(p.query("", ctx).length, 2);
        const res = p.query("wez", ctx);
        compare(res.length, 1);
        p.activate(res[0], {}, ctx);
        compare(ctx.log, [["focus", 7]]);
    }

    function test_files_provider() {
        const ctx = fakeCtx();
        const p = L.byName(R.list, "files");
        compare(p.query("", ctx), [], "no scan of all of ~ on an empty query");
        compare(p.query("neo", ctx), null);
        compare(ctx.runs[0].argv, ["fd", "--ignore-case", "--fixed-strings", "--max-results", "50", "--base-directory", "/home/u", "--", "neo"]);
        ctx.runs[0].cb("Projects/neoshell/\nsrc/neo.txt\n");
        const items = ctx.delivered;
        compare(items.length, 2);
        const dir = items.find(i => i.path === "/home/u/Projects/neoshell");
        compare(dir.title, "neoshell");
        compare(dir.subtitle, "~/Projects");
        compare(dir.glyph, "\uf07b");
        compare(p.copyText(dir), "/home/u/Projects/neoshell");
        p.activate(dir, {}, ctx);
        compare(ctx.log, [["exec", ["xdg-open", "/home/u/Projects/neoshell"]]]);
    }

    function test_unicode_provider() {
        const ctx = fakeCtx({
            unicode: [["😄", "grinning face with smiling eyes", "face-smiling"], ["→", "rightwards arrow"], ["☺", "white smiling face"]]
        });
        const p = L.byName(R.list, "unicode");
        const res = p.query("smil", ctx);
        compare(res.length, 2);
        compare(res.map(i => i.char).sort(), ["☺", "😄"].sort());
        const arrow = p.query("arrow", ctx)[0];
        compare(arrow.subtitle, "U+2192");
        p.activate(arrow, {}, ctx);
        compare(ctx.log, [["copy", "→"]]);
    }

    function test_unicode_search_is_fast_on_the_bundled_set() {
        // Build a set the size of shell/data/unicode.json (~44k entries).
        const entries = [];
        for (let i = 0; i < 44000; i++)
            entries.push([String.fromCodePoint(0x2000 + i), "glyph number " + i + " latin letter", i % 3 ? "" : "face-smiling"]);
        const ctx = fakeCtx({
            unicode: entries
        });
        const t0 = Date.now();
        L.byName(R.list, "unicode").query("smile", ctx);
        const ms = Date.now() - t0;
        verify(ms < 400, "unicode search took " + ms + " ms");
    }

    function test_keys_provider() {
        const ctx = fakeCtx({
            binds: [
                {
                    key: "Mod+T",
                    title: "Terminal",
                    argv: ["foot"]
                },
                {
                    key: "Print",
                    title: "Screenshot",
                    argv: ["sh", "-c", "grim"]
                }
            ]
        });
        const p = L.byName(R.list, "keys");
        const res = p.query("shot", ctx);
        compare(res.length, 1);
        compare(res[0].subtitle, "Print");
        p.activate(res[0], {}, ctx);
        compare(ctx.log, [["exec", ["sh", "-c", "grim"]]]);
    }
}
