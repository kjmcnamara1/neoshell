import QtQuick
import QtTest
import "../../shell/modules/bar/widgets/vpntree.js" as T

TestCase {
    name: "VpnTree"

    readonly property var data: [
        {
            code: "CH",
            name: "Switzerland",
            cities: [
                {
                    name: "Zurich",
                    servers: [
                        {
                            name: "CH#242",
                            load: 40
                        },
                        {
                            name: "CH#243",
                            load: 50
                        }
                    ]
                },
                {
                    name: "Geneva",
                    servers: [
                        {
                            name: "CH#9",
                            load: 10
                        }
                    ]
                }
            ]
        },
        {
            code: "DE",
            name: "Germany",
            cities: [
                {
                    name: "Berlin",
                    servers: [
                        {
                            name: "DE#1",
                            load: 20
                        }
                    ]
                }
            ]
        }
    ]

    function keys(rows) {
        return rows.map(r => r.key);
    }

    function test_collapsedByDefault() {
        compare(keys(T.rows(data, "", {})), ["c:CH", "c:DE"]);
    }

    function test_manualExpandCountryThenCity() {
        compare(keys(T.rows(data, "", {
            "c:CH": true
        })), ["c:CH", "y:CH/Zurich", "y:CH/Geneva", "c:DE"]);
        const r = T.rows(data, "", {
            "c:CH": true,
            "y:CH/Zurich": true
        });
        compare(keys(r), ["c:CH", "y:CH/Zurich", "s:CH#242", "s:CH#243", "y:CH/Geneva", "c:DE"]);
        compare(r[2].parent, "y:CH/Zurich");
        compare(r[2].depth, 2);
        compare(r[1].parent, "c:CH");
    }

    function test_countryMatchKeepsItsCitiesClosed() {
        compare(keys(T.rows(data, "germ", {})), ["c:DE"]);
        compare(T.rows(data, "swit", {})[0].open, false);
    }

    function test_cityMatchOpensCountryOnly() {
        compare(keys(T.rows(data, "geneva", {})), ["c:CH", "y:CH/Geneva"]);
    }

    function test_serverMatchOpensParentsAndFiltersServers() {
        compare(keys(T.rows(data, "ch#243", {})), ["c:CH", "y:CH/Zurich", "s:CH#243"]);
    }

    function test_codeMatchesCountryAndItsServer() {
        compare(keys(T.rows(data, "de", {})), ["c:DE", "y:DE/Berlin", "s:DE#1"]);
    }

    function test_noMatch() {
        compare(T.rows(data, "zzz", {}).length, 0);
    }

    function test_manualCollapseBeatsFilter() {
        compare(keys(T.rows(data, "ch#243", {
            "c:CH": false
        })), ["c:CH"]);
    }
}
