import QtQuick
import qs.services
import qs.theme
import "../../../services/weather.js" as W

// Multi-colour weather icon drawn on a 24x24 Canvas grid: sun/moon, cloud,
// and precipitation layers each keep their own colour.
Canvas {
    id: root

    property int code: 0
    property bool isDay: true
    property real size: Theme.fontSize + 4

    implicitWidth: size
    implicitHeight: size
    antialiasing: true
    onCodeChanged: requestPaint()
    onIsDayChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        if (width <= 0 || height <= 0)
            return;
        ctx.save();
        ctx.scale(width / 24, height / 24);

        const p = W.parts(root.code, root.isDay);
        const solo = p.cloud === "" && p.precip === "";
        const yOff = p.precip !== "" ? -1.5 : 1;

        function drawSun(cx, cy, r, rayLen) {
            ctx.fillStyle = "#FACC15";
            ctx.beginPath();
            ctx.arc(cx, cy, r, 0, Math.PI * 2);
            ctx.fill();
            ctx.strokeStyle = "#FACC15";
            ctx.lineWidth = solo ? 1.8 : 1.4;
            ctx.lineCap = "round";
            for (let i = 0; i < 8; i++) {
                const a = i * Math.PI / 4;
                ctx.beginPath();
                ctx.moveTo(cx + Math.cos(a) * (r + 1.8), cy + Math.sin(a) * (r + 1.8));
                ctx.lineTo(cx + Math.cos(a) * (r + 1.8 + rayLen), cy + Math.sin(a) * (r + 1.8 + rayLen));
                ctx.stroke();
            }
        }

        function drawMoon(cx, cy, r) {
            ctx.fillStyle = Weather.tones.moon;
            ctx.beginPath();
            ctx.arc(cx, cy, r, 0, Math.PI * 2);
            ctx.fill();
            ctx.globalCompositeOperation = "destination-out";
            ctx.beginPath();
            ctx.arc(cx + r * 0.45, cy - r * 0.35, r * 0.85, 0, Math.PI * 2);
            ctx.fill();
            ctx.globalCompositeOperation = "source-over";
        }

        function drawCloud(dx, dy, s, colour) {
            ctx.save();
            ctx.translate(dx, dy);
            ctx.scale(s, s);
            ctx.fillStyle = colour;
            ctx.beginPath();
            ctx.arc(7.5, 13.5, 3.5, 0, Math.PI * 2);
            ctx.arc(11.5, 10.5, 4.5, 0, Math.PI * 2);
            ctx.arc(15.5, 12.0, 3.2, 0, Math.PI * 2);
            ctx.arc(17.0, 14.0, 2.8, 0, Math.PI * 2);
            ctx.rect(7.5, 13.0, 9.5, 4.0);
            ctx.fill();
            ctx.restore();
        }

        function drawDrops(xs, y0, len, colour) {
            ctx.strokeStyle = colour;
            ctx.lineWidth = 1.7;
            ctx.lineCap = "round";
            for (const x of xs) {
                ctx.beginPath();
                ctx.moveTo(x, y0);
                ctx.lineTo(x - 1.2, y0 + len);
                ctx.stroke();
            }
        }

        function drawDots(pts, r, colour) {
            ctx.fillStyle = colour;
            for (const pt of pts) {
                ctx.beginPath();
                ctx.arc(pt[0], pt[1], r, 0, Math.PI * 2);
                ctx.fill();
            }
        }

        function drawBolt(cx, y0) {
            ctx.fillStyle = "#FACC15";
            ctx.beginPath();
            ctx.moveTo(cx + 0.8, y0);
            ctx.lineTo(cx - 1.6, y0 + 3.4);
            ctx.lineTo(cx + 0.1, y0 + 3.4);
            ctx.lineTo(cx - 0.9, y0 + 6.8);
            ctx.lineTo(cx + 2.1, y0 + 2.7);
            ctx.lineTo(cx + 0.3, y0 + 2.7);
            ctx.closePath();
            ctx.fill();
        }

        if (p.back === "sun")
            drawSun(solo ? 12 : 16.5, solo ? 12 : 7.5 + (p.precip !== "" ? -1 : 0), solo ? 4.8 : 3.4, solo ? 2.6 : 1.7);
        else if (p.back === "moon")
            drawMoon(solo ? 12 : 16.5, solo ? 12 : 7.5 + (p.precip !== "" ? -1 : 0), solo ? 6.2 : 4.2);

        if (p.cloud === "double")
            drawCloud(3.5, yOff - 2.0, 0.78, "#7C879B");
        if (p.cloud !== "")
            drawCloud(0, yOff, 1, Weather.tones.cloud);

        if (p.precip === "drizzle")
            drawDrops([9.5, 14.5], 17.2, 2.8, Weather.tones.rain);
        else if (p.precip === "rain")
            drawDrops([8.0, 12.2, 16.4], 17.0, 3.6, Weather.tones.rain);
        else if (p.precip === "sleet") {
            drawDrops([8.2, 16.2], 17.0, 3.2, Weather.tones.rain);
            drawDots([[12.0, 18.8]], 1.3, Weather.tones.snow);
        } else if (p.precip === "snow")
            drawDots([[8.0, 18.6], [12.0, 19.6], [16.0, 18.6]], 1.35, Weather.tones.snow);
        else if (p.precip === "fog") {
            ctx.strokeStyle = Weather.tones.fog;
            ctx.lineWidth = 1.9;
            ctx.lineCap = "round";
            for (const y of [13.5, 16.8, 20.1]) {
                ctx.beginPath();
                ctx.moveTo(4.5, y);
                ctx.lineTo(19.5, y);
                ctx.stroke();
            }
        } else if (p.precip === "storm") {
            drawDrops([7.4, 16.8], 17.0, 3.2, Weather.tones.rain);
            drawBolt(12.0, 15.8);
        } else if (p.precip === "hail") {
            drawDots([[7.4, 18.8], [16.8, 18.8]], 1.35, Weather.tones.snow);
            drawBolt(12.0, 15.8);
        }

        ctx.restore();
    }
}
