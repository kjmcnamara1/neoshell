.pragma library

// Pure helpers for the package info popup (`nsh updates info <source> <name>`).
// source: "repo" | "aur" (yay -Sii) or "mise" (mise tool).

function command(source, name) {
    return source === "mise" ? ["mise", "tool", name] : ["yay", "-Sii", name];
}

// "Key : value" (yay/pacman) and "Key:   value" (mise) lines into
// [{label, value}]. Indented lines continue the previous value (pacman's
// Optional Deps); blank lines and "None" values are dropped.
function parse(text) {
    const out = [];
    for (const line of String(text || "").split("\n")) {
        if (!line.trim())
            continue;
        const m = /^(\S[^:]*?)\s*:\s*(.*)$/.exec(line);
        if (m && !/^\s/.test(line)) {
            out.push({
                label: m[1],
                value: m[2].trim()
            });
        } else if (out.length > 0) {
            const last = out[out.length - 1];
            last.value = last.value ? last.value + "\n" + line.trim() : line.trim();
        }
    }
    return out.filter(r => r.value !== "" && r.value !== "None");
}

// "label: value" lines, values aligned.
function asText(rs) {
    const w = rs.reduce((m, r) => Math.max(m, r.label.length), 0);
    return rs.map(r => (r.label + ":").padEnd(w + 1) + " " + r.value.replace(/\n/g, "\n" + " ".repeat(w + 2))).join("\n");
}
