import QtQuick
import QtTest
import "../../shell/services/mediastreams.js" as M

TestCase {
    name: "MediaStreams"

    // Measured on Brave: YouTube (229) and flowtunes (88) audible, 126 an idle silent stream.
    function test_pauseFindsTheStreamThatWentQuiet() {
        compare(M.flipped(false, 1000, ["88", "229"], ["88"], {}), "229");
    }

    function test_playFindsTheStreamThatStarted() {
        compare(M.flipped(true, 1000, ["88"], ["88", "229"], {
            "88": 0,
            "229": 1100
        }), "229");
    }

    function test_ambiguousStoresNothing() {
        compare(M.flipped(false, 1000, ["88", "229"], [], {}), null);
        compare(M.flipped(true, 1000, [], ["88", "229"], {
            "88": 900,
            "229": 1100
        }), null);
        compare(M.flipped(false, 1000, ["88"], ["88"], {}), null);
    }

    function test_pinned() {
        const text = "Found \"default\" metadata 40\n" + "update: id:0 key:'default.audio.sink' value:'{\"name\":\"bluez\"}' type:'Spa:String:JSON'\n" + "update: id:126 key:'target.object' value:'61' type:'Spa:Id'\n" + "update: id:126 key:'target.node' value:'60' type:'Spa:Id'\n" + "update: id:88 key:'target.node' value:'60' type:'Spa:Id'\n";
        compare(M.pinned(text), [126, 88]);
        compare(M.pinned(""), []);
    }

    function test_isRemote() {
        compare(M.isRemote({
            dbusName: "org.mpris.MediaPlayer2.kdeconnect.mpris_d40993d230774d4696987e4a78bd0419",
            desktopEntry: "org.kde.kdeconnect.app"
        }), true);
        compare(M.isRemote({
            dbusName: "org.mpris.MediaPlayer2.GSConnect.123",
            desktopEntry: "org.gnome.Shell.Extensions.GSConnect"
        }), true);
        compare(M.isRemote({
            dbusName: "org.mpris.MediaPlayer2.Valent.1",
            desktopEntry: "ca.andyholmes.Valent"
        }), true);
        compare(M.isRemote({
            dbusName: "org.mpris.MediaPlayer2.custom",
            desktopEntry: "org.kde.kdeconnect.daemon"
        }), true);
        compare(M.isRemote({
            dbusName: "org.mpris.MediaPlayer2.youtfast",
            desktopEntry: "youtfast"
        }), false);
        compare(M.isRemote({
            dbusName: "org.mpris.MediaPlayer2.firefox.instance_1_2",
            desktopEntry: "firefox"
        }), false);
        compare(M.isRemote({
            dbusName: "org.mpris.MediaPlayer2.chromium.instance123",
            desktopEntry: "chromium"
        }), false);
        compare(M.isRemote({
            dbusName: "org.mpris.MediaPlayer2.spotify",
            desktopEntry: "spotify"
        }), false);
        compare(M.isRemote({
            dbusName: "org.mpris.MediaPlayer2.mpv",
            desktopEntry: "mpv"
        }), false);
        compare(M.isRemote({
            dbusName: "org.mpris.MediaPlayer2.equivalent",
            desktopEntry: "equivalent"
        }), false);
        compare(M.isRemote(null), false);
        compare(M.isRemote({}), false);
    }
}
