pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.config
import "ai.js" as A

// AI plan quotas (vendored helpers/aiquotas/fetch-usage.sh) every [ai] quotaInterval
// minutes, and local Claude Code, Antigravity and opencode token/cost totals (helpers/nsh-ai-stats, which
// keeps its own incremental cache) every [ai] statsInterval minutes. Both on
// `nsh ai refresh`. Failures back off up to 30 min and keep the last data.
Singleton {
    id: root

    readonly property var providers: Config.get("ai.providers", ["claude"])
    readonly property int warnAt: Config.get("ai.warn", 70)
    readonly property int urgentAt: Config.get("ai.urgent", 90)
    readonly property int quotaIntervalMs: Math.max(1, Config.get("ai.quotaInterval", 5)) * 60000
    readonly property int statsIntervalMs: Math.max(1, Config.get("ai.statsInterval", 10)) * 60000

    property var quotas: [] // per provider, see ai.js parseQuotas
    property real quotaAt: 0 // epoch s the quota data was captured
    property var stats: null // nsh-ai-stats output
    property real statsAt: 0 // epoch ms
    property string quotaError: ""
    property string statsError: ""
    readonly property string error: [quotaError, statsError].filter(e => e !== "").join("; ")
    readonly property var topQuota: A.topQuota(quotas, warnAt, urgentAt) // null until data
    readonly property bool ready: topQuota !== null
    // The system default agent (ShellState `aiDefaultAgent`, set from the popup or
    // `nsh ai setDefault`): a provider/agent id, "" for none.
    readonly property string defaultAgent: ShellState.get("aiDefaultAgent", "")
    readonly property string barMode: Config.get("ai.barQuota", "default")
    // What the bar widget colours by: [ai] barQuota (see ai.js barQuota).
    readonly property var barQuota: A.barQuota(quotas, barMode, defaultAgent, warnAt, urgentAt)

    // The default agent's `[ai.agents]` argv, [] when none is set or it has no command.
    readonly property var defaultArgv: defaultAgent === "" ? [] : (Config.get("ai.agents", {})[defaultAgent] ?? [])

    // Shell-quoted argv, ready for `sh -c` or a compositor keybind.
    function shellQuote(argv: var): string {
        return argv.map(a => /^[A-Za-z0-9_@%+=:,.\/-]+$/.test(a) ? a : "'" + String(a).replace(/'/g, "'\\''") + "'").join(" ");
    }

    // Open the default agent in a terminal (as Enter in the popup does). False when unset.
    function openDefault(): bool {
        if (defaultArgv.length === 0)
            return false;
        Terminal.run(defaultArgv, []);
        return true;
    }

    function setDefaultAgent(id: string): void {
        ShellState.set("aiDefaultAgent", id === "" ? null : id);
    }
    readonly property bool busy: quotaProc.running || statsProc.running

    property var levels: ({}) // "<provider>/<window>" → ok|warn|urgent, for crossings
    property int quotaFailures: 0
    property int statsFailures: 0

    function refresh(): void {
        refreshQuotas(true);
        refreshStats();
    }

    // The provider list arrives with the config, possibly after the first
    // fetch started: fetch again for the new list (past the helper's cache,
    // which may hold the old list's result).
    property bool quotaAgain: false
    onProvidersChanged: refreshQuotas(true)

    // force: skip the helper's own 55 s cache (manual refresh).
    function refreshQuotas(force: bool): void {
        if (quotaProc.running) {
            quotaAgain = quotaAgain || force;
            return;
        }
        const cache = Paths.cacheDir + "/ai-quotas";
        quotaProc.environment = {
            CACHE_FILE: cache + "/usage.json",
            CLAUDE_FALLBACK_STATE_FILE: cache + "/claude-fallback.json",
            ANTIGRAVITY_STATE_FILE: cache + "/antigravity-api.json",
            ANTIGRAVITY_USAGE_FILE: cache + "/antigravity-native.json",
            AIQ_CLAUDE_ENABLED: providers.indexOf("claude") >= 0 ? "1" : "0",
            AIQ_ANTIGRAVITY_ENABLED: providers.indexOf("antigravity") >= 0 ? "1" : "0",
            AIQ_OPENCODE_ENABLED: providers.indexOf("opencode") >= 0 ? "1" : "0",
            AIQ_FORCE_REFRESH: force ? "1" : "0"
        };
        quotaProc.running = true;
    }

    function refreshStats(): void {
        if (!statsProc.running)
            statsProc.running = true;
    }

    function level(percent: real): string {
        return A.level(percent, warnAt, urgentAt);
    }

    function compact(n: real): string {
        return A.compact(n);
    }

    function finishQuotas(text: string): void {
        if (quotaAgain) {
            quotaAgain = false;
            refreshQuotas(true);
            return;
        }
        const r = A.parseQuotas(text, providers);
        if (r.error || r.providers.length === 0) {
            quotaFailures++;
            quotaError = "quota: " + (r.error || "no provider data");
            quotaTimer.interval = A.backoff(quotaFailures, 30000, 1800000);
            console.warn("ai:", quotaError + ", retrying in", quotaTimer.interval / 1000, "s");
        } else {
            quotaFailures = 0;
            const bad = r.providers.filter(p => !p.ok).map(p => p.label + " " + (p.reason || p.status));
            quotaError = bad.length ? "quota: " + bad.join(", ") : "";
            quotas = r.providers;
            quotaAt = r.capturedAt;
            const c = A.crossings(levels, r.providers, warnAt, urgentAt);
            levels = c.levels;
            for (const e of c.events)
                notify(e);
            quotaTimer.interval = quotaIntervalMs;
        }
        quotaTimer.restart();
    }

    function finishStats(text: string): void {
        const r = A.parseStats(text);
        if (r.error) {
            statsFailures++;
            statsError = "stats: " + r.error;
            statsTimer.interval = A.backoff(statsFailures, 30000, 1800000);
            console.warn("ai:", statsError + ", retrying in", statsTimer.interval / 1000, "s");
        } else {
            statsFailures = 0;
            statsError = "";
            stats = r;
            statsAt = Date.now();
            statsTimer.interval = statsIntervalMs;
        }
        statsTimer.restart();
    }

    // shortcut: log only; route through the notifications module once it exists (M11).
    function notify(e: var): void {
        const reset = e.resetAt > 0 ? ", resets " + new Date(e.resetAt * 1000).toLocaleTimeString(Qt.locale(), "HH:mm") : "";
        console.info("ai:", e.label, e.window, "quota at", Math.round(e.percent) + "%", "(" + e.level + reset + ")");
    }

    function summary(): string {
        const s = stats;
        const brief = t => t ? {
                tokens: t.tokens,
                cost: t.cost,
                messages: t.messages
            } : null;
        return JSON.stringify({
            ready: ready,
            error: error,
            topQuota: topQuota,
            barQuota: barQuota,
            defaultAgent: defaultAgent,
            quotaAt: quotaAt,
            quotas: quotas.map(p => ({
                        id: p.id,
                        status: p.status,
                        plan: p.plan,
                        stale: p.stale,
                        source: p.source,
                        windows: p.windows
                    })),
            stats: s ? {
                date: s.date,
                today: brief(s.today),
                d7: brief(s.d7),
                d30: brief(s.d30),
                unpriced: s.unpriced
            } : null,
            statsAt: statsAt
        });
    }

    onQuotaIntervalMsChanged: if (quotaFailures === 0 && quotaTimer.running) {
        quotaTimer.interval = quotaIntervalMs;
        quotaTimer.restart();
    }
    onStatsIntervalMsChanged: if (statsFailures === 0 && statsTimer.running) {
        statsTimer.interval = statsIntervalMs;
        statsTimer.restart();
    }

    Component.onCompleted: {
        refreshQuotas(false);
        refreshStats();
    }

    Timer {
        id: quotaTimer

        onTriggered: root.refreshQuotas(false)
    }

    Timer {
        id: statsTimer

        onTriggered: root.refreshStats()
    }

    Process {
        id: quotaProc

        command: ["sh", Paths.helper("aiquotas/fetch-usage.sh")]
        stdout: StdioCollector {
            onStreamFinished: root.finishQuotas(this.text)
        }
    }

    Process {
        id: statsProc

        command: [Paths.helper("nsh-ai-stats")]
        stdout: StdioCollector {
            onStreamFinished: root.finishStats(this.text)
        }
    }

    IpcHandler {
        target: "ai"

        function refresh(): void {
            root.refresh();
        }
        function summary(): string {
            return root.summary();
        }
        // The default agent's id, "" for none.
        function defaultAgent(): string {
            return root.defaultAgent;
        }
        // The default agent's command (shell-quoted `[ai.agents]` argv), "" when none.
        function defaultCommand(): string {
            return root.shellQuote(root.defaultArgv);
        }
        // Open the default agent in a terminal; "no default agent" when unset.
        function openDefault(): string {
            return root.openDefault() ? "ok" : "no default agent";
        }
        // Make <id> (e.g. "claude") the default agent; "" clears it.
        function setDefault(id: string): void {
            root.setDefaultAgent(id);
        }
    }
}
