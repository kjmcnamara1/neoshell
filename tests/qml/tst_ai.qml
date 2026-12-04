import QtQuick
import QtTest
import "../../shell/services/ai.js" as A

TestCase {
    name: "Ai"

    readonly property string sample: JSON.stringify({
        captured_at: 1796362133,
        claude: {
            status: "ok",
            plan: "Pro",
            source: "oauth",
            stale: false,
            entries: [
                {
                    name: "5h",
                    percentUsed: 92,
                    resetAt: 1796371800
                },
                {
                    name: "Weekly",
                    percentUsed: "53",
                    resetAt: 1796382000
                },
                {
                    name: "broken"
                }
            ]
        },
        codex: {
            status: "ok",
            entries: [
                {
                    name: "5h",
                    percentUsed: 99
                }
            ]
        }
    })

    function test_parseQuotas() {
        const r = A.parseQuotas(sample, ["claude"]);
        compare(r.error, undefined);
        compare(r.capturedAt, 1796362133);
        compare(r.providers.length, 1);
        const p = r.providers[0];
        compare(p.id, "claude");
        compare(p.label, "Claude");
        compare(p.plan, "Pro");
        verify(p.ok);
        compare(p.windows.length, 2);
        compare(p.windows[1].percent, 53);
        compare(p.percent, 92);
        compare(p.window, "5h");
        compare(p.resetAt, 1796371800);
    }

    function test_parseQuotasAllProvidersWithoutFilter() {
        compare(A.parseQuotas(sample, null).providers.length, 2);
    }

    function test_parseQuotasErrors() {
        verify(A.parseQuotas("", null).error);
        verify(A.parseQuotas("nope", null).error);
        verify(A.parseQuotas("[1]", null).error);
        const r = A.parseQuotas(JSON.stringify({
            claude: {
                status: "unavailable",
                reason: "not_authenticated",
                error: "log in"
            }
        }), null);
        const p = r.providers[0];
        verify(!p.ok);
        compare(p.percent, -1);
        compare(p.reason, "not_authenticated");
        compare(p.message, "log in");
        compare(A.topQuota(r.providers, 70, 90), null);
    }

    function test_percentClamped() {
        const p = A.parseQuotas(JSON.stringify({
            claude: {
                status: "ok",
                entries: [
                    {
                        name: "x",
                        percentUsed: 140
                    }
                ]
            }
        }), null).providers[0];
        compare(p.percent, 100);
        compare(p.resetAt, 0);
    }

    function test_level() {
        compare(A.level(69.9, 70, 90), "ok");
        compare(A.level(70, 70, 90), "warn");
        compare(A.level(90, 70, 90), "urgent");
        compare(A.level(-1, 70, 90), "ok");
    }

    function test_topQuota() {
        const t = A.topQuota(A.parseQuotas(sample, null).providers, 70, 90);
        compare(t.provider, "codex");
        compare(t.percent, 99);
        compare(t.level, "urgent");
    }

    function test_crossingsOncePerThreshold() {
        const mk = pct => A.parseQuotas(JSON.stringify({
                claude: {
                    status: "ok",
                    entries: [
                        {
                            name: "5h",
                            percentUsed: pct
                        }
                    ]
                }
            }), null).providers;
        let c = A.crossings({}, mk(50), 70, 90);
        compare(c.events.length, 0);
        c = A.crossings(c.levels, mk(75), 70, 90);
        compare(c.events.length, 1);
        compare(c.events[0].level, "warn");
        c = A.crossings(c.levels, mk(80), 70, 90);
        compare(c.events.length, 0);
        c = A.crossings(c.levels, mk(95), 70, 90);
        compare(c.events.length, 1);
        compare(c.events[0].level, "urgent");
        c = A.crossings(c.levels, mk(96), 70, 90);
        compare(c.events.length, 0);
        // provider failed this round: levels kept, no re-notify afterwards
        c = A.crossings(c.levels, [], 70, 90);
        compare(c.levels["claude/5h"], "urgent");
        c = A.crossings(c.levels, mk(97), 70, 90);
        compare(c.events.length, 0);
        // window reset re-arms
        c = A.crossings(c.levels, mk(5), 70, 90);
        c = A.crossings(c.levels, mk(71), 70, 90);
        compare(c.events.length, 1);
    }

    function test_crossingsFirstDataAlreadyHigh() {
        const p = A.parseQuotas(sample, ["claude"]).providers;
        const c = A.crossings({}, p, 70, 90);
        compare(c.events.length, 1);
        compare(c.events[0].window, "5h");
    }

    function test_parseStats() {
        verify(A.parseStats("").error);
        compare(A.parseStats('{"ok":false,"error":"boom"}').error, "boom");
        verify(A.parseStats('{"ok":true}').error);
        const s = A.parseStats('{"ok":true,"today":{"tokens":{"total":5},"cost":1}}');
        compare(s.today.tokens.total, 5);
    }

    function test_compact() {
        compare(A.compact(999), "999");
        compare(A.compact(1234), "1.2k");
        compare(A.compact(25668838), "26M");
        compare(A.compact(1806234394), "1.8B");
        compare(A.compact("x"), "?");
    }

    function test_backoff() {
        compare(A.backoff(1, 1000, 60000), 1000);
        compare(A.backoff(3, 1000, 60000), 4000);
        compare(A.backoff(20, 1000, 60000), 60000);
    }
}
