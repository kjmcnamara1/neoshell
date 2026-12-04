.pragma library

// Pure layout for the monitor-profile switcher (tested in tst_outputsview.qml).

// Logical size of a profile output: mode / scale, swapped for 90/270.
// sizes: {id: [w, h]} from the live outputs, used when the mode is unknown.
function logicalSize(o, sizes) {
    var w = 0, h = 0;
    var m = /^(\d+)x(\d+)/.exec(o.mode || "");
    var scale = o.scale > 0 ? o.scale : 1;
    if (m) {
        w = Number(m[1]) / scale;
        h = Number(m[2]) / scale;
        if (/(^|-)(90|270)$/.test(o.transform || ""))
            w = [h, h = w][0];
    } else if (sizes && sizes[o.id]) {
        w = sizes[o.id][0];
        h = sizes[o.id][1];
    }
    if (w <= 0 || h <= 0) {
        w = 1920;
        h = 1080;
    }
    return [Math.round(w), Math.round(h)];
}

// Rectangles for the enabled outputs, scaled to fit boxW × boxH and centred.
// Returns [{id, x, y, w, h}] in box coordinates.
function rects(outputs, sizes, boxW, boxH) {
    var on = (outputs || []).filter(function (o) {
        return o.enabled !== false;
    });
    if (on.length === 0)
        return [];
    var items = on.map(function (o) {
        var s = logicalSize(o, sizes);
        var p = o.position || [0, 0];
        return {
            id: o.id,
            x: p[0],
            y: p[1],
            w: s[0],
            h: s[1]
        };
    });
    var minX = Math.min.apply(null, items.map(function (r) {
        return r.x;
    }));
    var minY = Math.min.apply(null, items.map(function (r) {
        return r.y;
    }));
    var maxX = Math.max.apply(null, items.map(function (r) {
        return r.x + r.w;
    }));
    var maxY = Math.max.apply(null, items.map(function (r) {
        return r.y + r.h;
    }));
    var k = Math.min(boxW / (maxX - minX), boxH / (maxY - minY));
    var offX = (boxW - (maxX - minX) * k) / 2, offY = (boxH - (maxY - minY) * k) / 2;
    return items.map(function (r) {
        return {
            id: r.id,
            x: offX + (r.x - minX) * k,
            y: offY + (r.y - minY) * k,
            w: r.w * k,
            h: r.h * k
        };
    });
}

// Short label for an output id ("Dell Inc. DELL S3221QS ABC" -> "DELL S3221QS").
function shortName(id) {
    var parts = String(id).split(" ");
    return parts.length >= 3 ? parts.slice(-3, -1).join(" ") : String(id);
}
