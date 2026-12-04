import QtQuick
import QtTest
import "../../shell/services/gamma.js" as G

TestCase {
    name: "Gamma"

    function opts(extra) {
        return Object.assign({
            mode: "auto",
            temp: 4500,
            dayTemp: 6500,
            nightTemp: 4000,
            sunrise: "",
            sunset: "",
            transition: 1800,
            located: false,
            lat: 0,
            lon: 0
        }, extra);
    }

    function test_off() {
        compare(G.args(opts({
            mode: "off"
        })), []);
        compare(G.args(opts({
            mode: "bogus"
        })), []);
    }

    function test_manualKeepsHighAboveLow() {
        compare(G.args(opts({
            mode: "manual",
            temp: 4500
        })), ["-t", "4500", "-T", "4501", "-S", "07:00", "-s", "19:00"]);
        compare(G.args(opts({
            mode: "manual",
            temp: 99999
        })), ["-t", "6500", "-T", "6501", "-S", "07:00", "-s", "19:00"]);
    }

    function test_autoLocation() {
        compare(G.args(opts({
            located: true,
            lat: 40.71,
            lon: -74.01
        })), ["-t", "4000", "-T", "6500", "-l", "40.71", "-L", "-74.01"]);
    }

    function test_autoFixedTimesWinOverLocation() {
        compare(G.args(opts({
            located: true,
            lat: 1,
            lon: 2,
            sunrise: "06:30",
            sunset: "20:15"
        })), ["-t", "4000", "-T", "6500", "-S", "06:30", "-s", "20:15", "-d", "1800"]);
    }

    function test_autoWithoutLocationUsesFallbackTimes() {
        compare(G.args(opts({
            sunrise: "25:00",
            sunset: "20:00",
            transition: 0
        })), ["-t", "4000", "-T", "6500", "-S", "07:00", "-s", "19:00"]);
    }

    function test_autoDayAboveNight() {
        compare(G.args(opts({
            dayTemp: 3000,
            nightTemp: 3500,
            located: true
        })).slice(0, 4), ["-t", "3500", "-T", "3501"]);
    }

    function test_validTime() {
        verify(G.validTime("7:05"));
        verify(G.validTime("23:59"));
        verify(!G.validTime("24:00"));
        verify(!G.validTime("12:60"));
        verify(!G.validTime(""));
        verify(!G.validTime("noon"));
    }

    function test_toggled() {
        compare(G.toggled("auto", "auto"), "off");
        compare(G.toggled("manual", "auto"), "off");
        compare(G.toggled("off", "manual"), "manual");
        compare(G.toggled("off", "off"), "auto");
        compare(G.toggled("off", "nope"), "auto");
    }

    function test_clampTemp() {
        compare(G.clampTemp(500), 1000);
        compare(G.clampTemp("4321.6"), 4322);
        compare(G.clampTemp("x"), 6500);
    }
}
