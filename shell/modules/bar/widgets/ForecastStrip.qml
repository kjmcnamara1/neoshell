pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.theme
import "../../../services/weather.js" as W

// One horizontal forecast row: per column a label, a coloured weather glyph,
// the temperature(s) and the rain chance, over a smoothed temperature curve
// (two curves, max and min, when `low` is set). `items` are Weather.hourly or
// Weather.daily entries; `label(item)` and `high(item)` / `low(item)` read them.
Item {
    id: root

    property var items: []
    property var label: it => ""
    property var high: it => it.temp
    property var low: null
    property var isDay: it => true
    readonly property real colW: items.length > 0 ? width / items.length : width
    readonly property real graphTop: Theme.s(58)
    readonly property real graphH: Theme.s(54)
    readonly property var range: {
        const vals = [];
        for (const it of items) {
            vals.push(high(it));
            if (low)
                vals.push(low(it));
        }
        const lo = Math.min(...vals), hi = Math.max(...vals);
        return {
            lo: lo,
            span: Math.max(1, hi - lo)
        };
    }

    function yOf(v: real): real {
        return graphTop + graphH - (v - range.lo) / range.span * graphH;
    }

    implicitHeight: graphTop + graphH + Theme.s(44)

    Canvas {
        id: graph

        anchors.fill: parent
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const curve = (fn, colour, fill) => {
                const pts = root.items.map((it, i) => ({
                            x: (i + 0.5) * root.colW,
                            y: root.yOf(fn(it))
                        }));
                if (pts.length < 2)
                    return;
                const seg = W.smooth(pts);
                const path = () => {
                    ctx.moveTo(pts[0].x, pts[0].y);
                    for (const s of seg)
                        ctx.bezierCurveTo(s.c1x, s.c1y, s.c2x, s.c2y, s.x, s.y);
                };
                if (fill) {
                    ctx.beginPath();
                    path();
                    ctx.lineTo(pts[pts.length - 1].x, root.graphTop + root.graphH + 4);
                    ctx.lineTo(pts[0].x, root.graphTop + root.graphH + 4);
                    ctx.closePath();
                    const g = ctx.createLinearGradient(0, root.graphTop, 0, root.graphTop + root.graphH);
                    g.addColorStop(0, Qt.alpha(colour, 0.28));
                    g.addColorStop(1, Qt.alpha(colour, 0));
                    ctx.fillStyle = g;
                    ctx.fill();
                }
                ctx.beginPath();
                path();
                ctx.strokeStyle = colour;
                ctx.lineWidth = 2;
                ctx.stroke();
                for (const p of pts) {
                    ctx.beginPath();
                    ctx.arc(p.x, p.y, 2.5, 0, 2 * Math.PI);
                    ctx.fillStyle = colour;
                    ctx.fill();
                }
            };
            curve(root.high, Theme.accent2, true);
            if (root.low)
                curve(root.low, Theme.primary, false);
        }

        Connections {
            target: root

            function onItemsChanged(): void {
                graph.requestPaint();
            }
            function onWidthChanged(): void {
                graph.requestPaint();
            }
        }
    }

    Repeater {
        model: root.items

        Item {
            id: col

            required property var modelData
            required property int index

            x: index * root.colW
            width: root.colW
            height: root.height

            PopupText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.label(col.modelData)
                color: Theme.muted
                size: -1
            }

            PopupText {
                anchors.horizontalCenter: parent.horizontalCenter
                y: Theme.s(18)
                text: Weather.icon(col.modelData.code, root.isDay(col.modelData))
                color: Weather.color(col.modelData.code, root.isDay(col.modelData))
                size: 8
            }

            // temperature labels sit just above their curve points
            PopupText {
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.yOf(root.high(col.modelData)) - height - 4
                text: Math.round(root.high(col.modelData)) + "°"
                font.bold: true
                size: -1
            }

            PopupText {
                visible: root.low !== null
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.low ? root.yOf(root.low(col.modelData)) + 5 : 0
                text: root.low ? Math.round(root.low(col.modelData)) + "°" : ""
                color: Theme.muted
                size: -2
            }

            PopupText {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                visible: col.modelData.precipProb > 0
                text: "\u{F058C} " + col.modelData.precipProb + "%" // water
                color: Theme.info
                size: -2
            }
        }
    }
}
