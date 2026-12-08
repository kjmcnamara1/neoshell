import QtQuick
import qs.theme

// Bar chart of hourly 0-100 values (oldest left; null = no data) whose tops
// slant from one bar's level to the next, so it reads as a trend. Bars of
// charging hours (`charging[i]`) use the primary colour.
Canvas {
    id: root

    property var values: []
    property var charging: []
    property color color: Theme.fg
    property color chargeColor: Theme.primary

    onValuesChanged: requestPaint()
    onChargingChanged: requestPaint()
    onColorChanged: requestPaint()
    onChargeColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const v = values || [];
        const n = v.length;
        if (n === 0)
            return;
        const gap = 2;
        const bw = (width - gap * (n - 1)) / n;
        const level = i => i < 0 || i >= n || v[i] === null ? null : Math.max(0, Math.min(100, v[i])) / 100 * (height - 2);
        for (let i = 0; i < n; i++) {
            const mid = level(i);
            if (mid === null)
                continue;
            // Top corners: halfway to the neighbour's level (flat at a gap or the ends).
            const prev = level(i - 1);
            const next = level(i + 1);
            const left = prev === null ? mid : (prev + mid) / 2;
            const right = next === null ? mid : (mid + next) / 2;
            const x = i * (bw + gap);
            ctx.beginPath();
            ctx.moveTo(x, height);
            ctx.lineTo(x, height - Math.max(1, left));
            ctx.lineTo(x + bw, height - Math.max(1, right));
            ctx.lineTo(x + bw, height);
            ctx.closePath();
            ctx.fillStyle = Qt.alpha(charging && charging[i] ? chargeColor : color, 0.75);
            ctx.fill();
        }
    }
}
