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

    function test_barQuota() {
        const ps = A.parseQuotas(sample, null).providers;
        // "default" follows the default agent's own fullest window.
        const own = A.barQuota(ps, "default", "claude", 70, 90);
        compare(own.provider, "claude");
        verify(own.percent < 99);
        // No default, or a default without quota data: fullest overall.
        compare(A.barQuota(ps, "default", "", 70, 90).provider, "codex");
        compare(A.barQuota(ps, "default", "nope", 70, 90).provider, "codex");
        // "highest" ignores the default.
        compare(A.barQuota(ps, "highest", "claude", 70, 90).provider, "codex");
        compare(A.barQuota([], "default", "claude", 70, 90), null);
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

    function test_prettyModel() {
        compare(A.prettyModel("claude-sonnet-5-5"), "Sonnet 5.5");
        compare(A.prettyModel("claude-opus-5-5"), "Opus 5.5");
        compare(A.prettyModel("gpt-5-1-codex"), "GPT 5.1 Codex");
        compare(A.prettyModel("caveman-auto"), "Caveman Auto");
    }

    function test_insights() {
        const day = (date, total) => ({
                    date: date,
                    tokens: {
                        total: total
                    }
                });
        const out = A.insights({
            agents: {
                claude: {
                    d7: {
                        tokens: {
                            total: 5500000
                        },
                        cost: 1.5
                    },
                    today: {
                        messages: 3
                    },
                    daily30: [day("2026-12-05", 10), day("2026-12-06", 900), day("2026-12-07", 20)],
                    byModel30: [
                        {
                            model: "claude-sonnet-5-5",
                            tokens: {
                                total: 800
                            }
                        },
                        {
                            model: "claude-haiku-5-5",
                            tokens: {
                                total: 100
                            }
                        }
                    ]
                }
            }
        });
        compare(out[0], "Busiest day: Sunday");
        compare(out[1], "5.5M tokens this week");
        compare(out[2], "Mostly Sonnet 5.5");
        compare(out[3], "3 replies today");
        compare(out[4], "$1.50 this week");
        compare(A.insights(null).length, 0);
        compare(A.insights({
            agents: {}
        }).length, 0);
    }

    function test_dailyStacks() {
        const byModel = [
            {
                model: "m0"
            },
            {
                model: "m1"
            }
        ];
        const d0 = {
            date: "2026-12-01",
            cost: 0,
            tokens: {
                total: 0
            },
            byModel: {}
        };
        const d1 = {
            date: "2026-12-02",
            cost: 10,
            tokens: {
                total: 100
            },
            byModel: {
                m0: {
                    cost: 6,
                    tokens: 20
                },
                m1: {
                    cost: 3,
                    tokens: 60
                },
                m2: {
                    cost: 1,
                    tokens: 20
                }
            }
        };
        const d2 = {
            date: "2026-12-03",
            cost: 5,
            tokens: {
                total: 50
            }
        };

        // Priced: uses cost; segments ordered top-to-bottom (overflow -1, slot 1, slot 0).
        const priced = A.dailyStacks([d0, d1, d2], byModel, true, 2);
        compare(priced.peak, 10);
        compare(priced.days.length, 3);
        compare(priced.days[0].segments.length, 0);
        compare(priced.days[1].segments.length, 3);
        compare(priced.days[1].segments[0].slot, -1);
        compare(priced.days[1].segments[0].share, 0.1);
        compare(priced.days[1].segments[1].slot, 1);
        compare(priced.days[1].segments[1].share, 0.3);
        compare(priced.days[1].segments[2].slot, 0);
        compare(priced.days[1].segments[2].share, 0.6);
        // Fallback when byModel is absent: single slot 0 segment.
        compare(priced.days[2].segments.length, 1);
        compare(priced.days[2].segments[0].slot, 0);
        compare(priced.days[2].segments[0].share, 1);

        // Unpriced: uses tokens.
        const unpriced = A.dailyStacks([d1], byModel, false, 2);
        compare(unpriced.peak, 100);
        compare(unpriced.days[0].segments[0].slot, -1);
        compare(unpriced.days[0].segments[0].share, 0.2);
        compare(unpriced.days[0].segments[1].slot, 1);
        compare(unpriced.days[0].segments[1].share, 0.6);
        compare(unpriced.days[0].segments[2].slot, 0);
        compare(unpriced.days[0].segments[2].share, 0.2);

        // Empty / null inputs.
        const empty = A.dailyStacks(null, null, true, 6);
        compare(empty.days.length, 0);
        compare(empty.peak, 0.01);
    }

    function test_weeklyResetDays() {
        const dates = [];
        for (let i = 0; i < 30; i++) {
            const d = new Date(2026, 11, 1 + i);
            dates.push(d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0"));
        }
        const at = (y, m, d, h) => Math.round(new Date(y, m - 1, d, h || 0).getTime() / 1000);
        const now = new Date(2026, 11, 30, 12).getTime();
        // Next reset Jan 5 09:00: past resets Dec 29/22/15/8 (Dec 1 is index 0, skipped);
        // non-weekly and zero-reset windows are ignored, duplicates dedupe.
        const got = A.weeklyResetDays([
            {
                name: "5h",
                resetAt: at(2027, 1, 5, 9)
            },
            {
                name: "Weekly",
                resetAt: at(2027, 1, 5, 9)
            },
            {
                name: "Weekly Sonnet",
                resetAt: at(2027, 1, 5, 9)
            },
            {
                name: "Gemini - Weekly limit",
                resetAt: 0
            }
        ], dates, "claude", now);
        compare(got.join(","), "7,14,21,28");
        // Antigravity: only Gemini buckets count; its Claude & GPT weekly
        // window (different cadence here) must not add dividers.
        const agy = A.weeklyResetDays([
            {
                name: "Gemini - Weekly limit",
                resetAt: at(2027, 1, 5, 9)
            },
            {
                name: "Gemini Argon - Weekly limit",
                resetAt: at(2027, 1, 5, 9)
            },
            {
                name: "Claude & GPT - Weekly limit",
                resetAt: at(2026, 12, 30, 23)
            }
        ], dates, "antigravity", now);
        compare(agy.join(","), "7,14,21,28");
        compare(A.weeklyResetDays([
            {
                name: "Claude & GPT - Weekly limit",
                resetAt: at(2027, 1, 5, 9)
            }
        ], dates, "antigravity", now).length, 0);
        // A late-evening reset rounds to the next day's bar, and the future
        // reset itself (Dec 30 23:00, after `now`) is not drawn.
        const late = A.weeklyResetDays([
            {
                name: "Weekly",
                resetAt: at(2026, 12, 30, 23)
            }
        ], dates, "claude", now);
        compare(late.join(","), "2,9,16,23");
        compare(A.weeklyResetDays(null, null).length, 0);
        compare(A.weeklyResetDays([], dates, "claude", now).length, 0);
        compare(A.weeklyResetDays([
            {
                name: "Weekly",
                resetAt: 0
            }
        ], dates, "claude", now).length, 0);
    }
}
