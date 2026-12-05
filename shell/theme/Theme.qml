pragma Singleton

import QtQuick
import Quickshell
import qs.config

// Resolved design tokens. Literals are the onenord fallback used until the
// config helper has answered (or if it never does).
Singleton {
    id: root

    readonly property var t: Config.theme
    readonly property var glass: t.glass || {}
    readonly property var font: t.font || {}

    readonly property string name: t.name || "onenord"
    readonly property bool dark: (t.mode || "dark") === "dark"
    readonly property color bg: t.bg || "#2E3440"
    readonly property color surface: t.surface || "#3B4252"
    readonly property color overlay: t.overlay || "#4C566A"
    readonly property color fg: t.fg || "#C8D0E0"
    readonly property color muted: t.muted || "#919CB4"
    // Contrast against primary only (e.g. the calendar's today next to the selection).
    readonly property color accent: t.accent || "#88C0D0"
    readonly property color primary: t.primary || "#81A1C1" // selection / focus
    readonly property color accent2: t.accent2 || "#EBCB8B"
    readonly property color info: t.info || "#B48EAD"
    readonly property color ok: t.ok || "#A3BE8C"
    readonly property color warn: t.warn || "#D08F70"
    readonly property color urgent: t.urgent || "#D57780"
    readonly property color border: t.border || "#4C566A"

    readonly property real glassAlpha: glass.alpha ?? 0.87
    readonly property real glassBorder: glass.border ?? 0.12
    readonly property real glassHighlight: glass.highlight ?? 0.06
    readonly property real radius: glass.radius ?? 14
    readonly property real shadow: glass.shadow ?? 18
    readonly property real shadowAlpha: glass.shadowAlpha ?? 0.35
    readonly property string fontFamily: font.family || "JetBrainsMono NF"
    // [theme] size: spacing factor and font step per density.
    readonly property string size: Config.get("theme.size", "compact")
    readonly property real ui: size === "spacious" ? 1.5 : size === "cozy" ? 1.25 : 1
    readonly property int fontSize: (font.size || 13) + (size === "spacious" ? 2 : size === "cozy" ? 1 : 0)
    readonly property int popupPadding: s(12)

    // A length in compact px, scaled for [theme] size.
    function s(px: real): int {
        return Math.round(px * ui);
    }
    readonly property bool animations: Config.get("theme.animations", true)

    // Use for every animation duration so `theme.animations = false` disables all.
    function dur(ms: int): int {
        return animations ? ms : 0;
    }
}
