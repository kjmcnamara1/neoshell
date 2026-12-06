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
}
