import QtQuick
import qs.theme

// Filled line graph of 0-1 samples (oldest left), drawn under popup text.
Canvas {
    id: root

    property var values: []
    property color color: Theme.primary
    property int capacity: 60

    onValuesChanged: requestPaint()
    onColorChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const v = values || [];
        if (v.length < 2)
            return;
        const step = width / (capacity - 1);
        const x0 = width - (v.length - 1) * step;
        const y = s => height - Math.max(0, Math.min(1, s)) * (height - 2) - 1;
        ctx.beginPath();
        ctx.moveTo(x0, height);
        for (let i = 0; i < v.length; i++)
            ctx.lineTo(x0 + i * step, y(v[i]));
        ctx.lineTo(width, height);
        ctx.closePath();
        ctx.fillStyle = Qt.alpha(color, 0.22);
        ctx.fill();
        ctx.beginPath();
        for (let i = 0; i < v.length; i++)
            i === 0 ? ctx.moveTo(x0, y(v[0])) : ctx.lineTo(x0 + i * step, y(v[i]));
        ctx.strokeStyle = color;
        ctx.lineWidth = 1.5;
        ctx.stroke();
    }
}
