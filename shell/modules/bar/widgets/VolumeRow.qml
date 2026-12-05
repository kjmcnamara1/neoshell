import QtQuick

// Volume slider for a PipeWire node with its live peak drawn over the fill.
PopupSlider {
    required property var pw
    required property real peak
    readonly property bool ok: pw !== null && pw.audio !== null

    value: ok ? Math.min(1, pw.audio.volume) : 0
    detail: ok ? Math.round(pw.audio.volume * 100) + "%" : "—"
    dim: !ok || pw.audio.muted
    level: peak
    onMoved: v => {
        if (ok)
            pw.audio.volume = v;
    }
}
