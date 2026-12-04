import QtQuick
import QtTest
import "../../shell/services/wallpaper.js" as W

TestCase {
    name: "Wallpaper"

    function test_isImage() {
        verify(W.isImage("/a/b.JPG"));
        verify(W.isImage("/a/b c [3840x2160].png"));
        verify(W.isImage("/a/x.webp"));
        verify(!W.isImage("/a/readme.txt"));
        verify(!W.isImage("/a/noext"));
        verify(!W.isImage("/a.png/noext"));
    }

    function test_expandHome() {
        compare(W.expandHome("~/Pictures/walls", "/home/u"), "/home/u/Pictures/walls");
        compare(W.expandHome("/abs", "/home/u"), "/abs");
        compare(W.expandHome("~", "/home/u"), "/home/u");
    }

    function test_order_themeFirstThenDirsNatural() {
        const listing = ["/w/b10.jpg", "/w/sub/a.png", "/w/b2.jpg", "/t/bg/z.jpg", "/t/bg/notes.txt", "/w/B1.jpg", "/x/2.jpg", "/x/1.jpg", "/elsewhere/q.jpg", ""].join("\n");
        compare(W.order(listing, "/t/bg", ["/w/", "/x"]), ["/t/bg/z.jpg", "/w/B1.jpg", "/w/b2.jpg", "/w/b10.jpg", "/w/sub/a.png", "/x/1.jpg", "/x/2.jpg"]);
    }

    function test_order_dedupesOverlappingDirs() {
        compare(W.order("/w/a.jpg\n/w/sub/b.jpg", "", ["/w", "/w/sub"]), ["/w/a.jpg", "/w/sub/b.jpg"]);
        compare(W.order("", "/t", []), []);
    }

    function test_resolve() {
        const list = ["/a.jpg", "/b.jpg"];
        compare(W.resolve({
            "DP-1": "/c.jpg"
        }, "DP-1", "", list), "/c.jpg");
        compare(W.resolve({
            "DP-1": "/c.jpg"
        }, "HDMI-A-1", "/d.jpg", list), "/d.jpg");
        compare(W.resolve(null, "HDMI-A-1", "", list), "/a.jpg");
        compare(W.resolve({}, "X", "", []), "");
    }

    function test_assign() {
        const before = {
            "DP-1": "/a.jpg"
        };
        const after = W.assign(before, ["DP-1", "DP-2"], "/b.jpg");
        compare(after["DP-1"], "/b.jpg");
        compare(after["DP-2"], "/b.jpg");
        compare(before["DP-1"], "/a.jpg");
        compare(W.assign(undefined, ["X"], "/c.jpg"), {
            "X": "/c.jpg"
        });
    }

    function test_step() {
        const list = ["/a", "/b", "/c"];
        compare(W.step(list, "/a", 1), "/b");
        compare(W.step(list, "/c", 1), "/a");
        compare(W.step(list, "/a", -1), "/c");
        compare(W.step(list, "/zz", 1), "/a");
        compare(W.step(list, "/zz", -1), "/c");
        compare(W.step([], "/a", 1), "");
    }

    function test_pick() {
        compare(W.pick(["/a", "/b"], "/a", 0.99), "/b");
        compare(W.pick(["/a", "/b", "/c"], "/b", 0), "/a");
        compare(W.pick(["/a"], "/a", 0.5), "/a");
        compare(W.pick([], "", 0.5), "");
    }

    function test_clamp() {
        compare(W.clamp(5, 3), 2);
        compare(W.clamp(-1, 3), 0);
        compare(W.clamp(2, 0), 0);
    }

    function test_fileUrl() {
        compare(W.fileUrl("/a b/c #1 [4k].jpg"), "file:///a%20b/c%20%231%20%5B4k%5D.jpg");
        compare(W.fileUrl(""), "");
        compare(W.fileUrl("qrc:/x.png"), "qrc:/x.png");
    }
}
