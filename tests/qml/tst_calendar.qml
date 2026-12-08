import QtQuick
import QtTest
import "../../shell/modules/bar/widgets/calendar.js" as C

TestCase {
    name: "Calendar"

    function day(y, m, d) {
        return {
            y: y,
            m: m,
            d: d
        };
    }

    function test_daysInMonth() {
        compare(C.daysInMonth(2024, 1), 29);
        compare(C.daysInMonth(2026, 1), 28);
        compare(C.daysInMonth(2026, 11), 31);
        compare(C.daysInMonth(2026, 3), 30);
    }

    function test_addDaysCrossesMonthsYearsAndDst() {
        compare(C.addDays(day(2026, 11, 31), 1), day(2027, 0, 1));
        compare(C.addDays(day(2026, 2, 1), -1), day(2026, 1, 28));
        // US/EU DST transitions: still exactly one calendar day.
        compare(C.addDays(day(2026, 2, 7), 1), day(2026, 2, 8));
        compare(C.addDays(day(2026, 9, 25), 1), day(2026, 9, 26));
    }

    function test_addMonthsClampsDay() {
        compare(C.addMonths(day(2026, 0, 31), 1), day(2026, 1, 28));
        compare(C.addMonths(day(2024, 0, 31), 1), day(2024, 1, 29));
        compare(C.addMonths(day(2026, 0, 15), -1), day(2025, 11, 15));
        compare(C.addMonths(day(2026, 11, 4), 13), day(2028, 0, 4));
    }

    function test_weekday() {
        compare(C.weekday(day(2026, 11, 4)), 5); // Friday
        compare(C.weekday(day(2026, 11, 6)), 0); // Sunday
    }

    function test_isoWeek() {
        compare(C.isoWeek(day(2026, 0, 1)), 1); // Thursday
        compare(C.isoWeek(day(2027, 0, 1)), 53); // Friday of 2026-W53
        compare(C.isoWeek(day(2024, 11, 30)), 1); // Monday of 2025-W01
        compare(C.isoWeek(day(2026, 11, 4)), 49);
    }

    function test_gridMondayStart() {
        const g = C.grid(2026, 11, 1); // December 2026 starts on a Tuesday
        compare(g.length, 6);
        compare(g[0].days[0], {
            y: 2026,
            m: 10,
            d: 30,
            inMonth: false
        });
        compare(g[0].days[1], {
            y: 2026,
            m: 11,
            d: 1,
            inMonth: true
        });
        compare(g[0].week, 49);
        compare(g[4].days[3].d, 31);
        compare(g[4].week, 53);
        compare(g[5].days[0], {
            y: 2027,
            m: 0,
            d: 4,
            inMonth: false
        });
    }

    function test_gridSundayStart() {
        const g = C.grid(2026, 11, 0);
        compare(g[0].days[0].d, 29); // Sunday Nov 29
        compare(g[0].days[2].d, 1);
        compare(g[0].week, 49);
        // 7 is Sunday too (Qt::Sunday numbering).
        compare(C.grid(2026, 11, 7)[0].days[0].d, 29);
        compare(C.columns(1), [1, 2, 3, 4, 5, 6, 0]);
        compare(C.columns(0), [0, 1, 2, 3, 4, 5, 6]);
    }

    function test_stepActions() {
        const sel = day(2026, 11, 31), today = day(2026, 11, 4);
        compare(C.step(sel, "right", today), day(2027, 0, 1));
        compare(C.step(sel, "left", today), day(2026, 11, 30));
        compare(C.step(sel, "down", today), day(2027, 0, 7));
        compare(C.step(sel, "up", today), day(2026, 11, 24));
        compare(C.step(sel, "next_page", today), day(2027, 0, 31));
        compare(C.step(sel, "prev_page", today), day(2026, 10, 30));
        compare(C.step(sel, "today", today), today);
        compare(C.step(sel, "next_year", today), day(2027, 11, 31));
        compare(C.step(sel, "prev_year", today), day(2025, 11, 31));
        compare(C.step(sel, "activate", today), null);
    }

    function us(y, m, d) {
        return C.events(day(y, m, d), true, false).map(e => e.name).join(" | ");
    }

    function rc(y, m, d) {
        return C.events(day(y, m, d), false, true).map(e => e.name).join(" | ");
    }

    function test_usHolidays() {
        compare(us(2026, 0, 19), "Martin Luther King Jr. Day");
        compare(us(2026, 1, 16), "Washington's Birthday");
        compare(us(2026, 4, 25), "Memorial Day");
        compare(us(2026, 8, 7), "Labor Day");
        compare(us(2026, 9, 12), "Columbus Day");
        compare(us(2026, 10, 26), "Thanksgiving Day");
        compare(us(2026, 11, 25), "Christmas Day");
        compare(us(2026, 11, 24), "");
        // July 4 2026 is a Saturday: observed Friday the 3rd.
        compare(us(2026, 6, 3), "Independence Day (observed)");
        // Juneteenth 2022 was a Sunday: observed Monday; none before 2021.
        compare(us(2022, 5, 20), "Juneteenth (observed)");
        compare(us(2020, 5, 19), "");
        // Jan 1 2028 is a Saturday: observed Dec 31 2027.
        compare(us(2027, 11, 31), "New Year's Day (observed)");
        compare(C.events(null, true, true), []);
    }

    function test_easter() {
        compare(C.easter(2026), day(2026, 3, 5));
        compare(C.easter(2025), day(2025, 3, 20));
        compare(C.easter(2008), day(2008, 2, 23));
        compare(C.easter(2038), day(2038, 3, 25));
    }

    function test_catholicFeasts() {
        compare(rc(2026, 1, 18), "Ash Wednesday");
        compare(rc(2026, 3, 3), "Good Friday");
        compare(rc(2026, 3, 5), "Easter Sunday");
        compare(rc(2026, 4, 17), "Ascension of the Lord"); // USCCB Sunday
        compare(rc(2026, 4, 24), "Pentecost");
        compare(rc(2026, 5, 7), "Corpus Christi");
        compare(rc(2026, 10, 22), "Christ the King");
        compare(rc(2026, 0, 4), "Epiphany of the Lord");
        compare(rc(2026, 0, 11), "Baptism of the Lord");
        compare(rc(2029, 0, 8), "Baptism of the Lord"); // Epiphany on the 7th
        compare(rc(2026, 7, 15), "Assumption of Mary");
        compare(rc(2026, 11, 8), "Immaculate Conception");
        // Sunday Dec 27 2026: Holy Family; the feast of St. John drops.
        compare(rc(2026, 11, 27), "Holy Family");
        compare(rc(2022, 11, 30), "Holy Family"); // Christmas on a Sunday
        compare(rc(2026, 9, 18), ""); // St. Luke on a Sunday drops
        compare(rc(2023, 7, 6), "Transfiguration of the Lord"); // replaces the Sunday
        compare(rc(2024, 11, 9), "Immaculate Conception"); // Dec 8 a Sunday of Advent
        compare(rc(2024, 3, 8), "Annunciation of the Lord"); // Holy Week
        compare(rc(2035, 2, 17), "St. Joseph"); // Holy Week: Saturday before
        compare(rc(2022, 5, 23), "Nativity of St. John the Baptist"); // Sacred Heart on the 24th
        compare(rc(2022, 5, 24), "Sacred Heart of Jesus");
        compare(rc(2026, 1, 22), ""); // Chair of St. Peter on a Sunday drops
        compare(C.events(day(2026, 11, 25), true, true), [
            {
                name: "Christmas Day",
                kind: "us"
            },
            {
                name: "Christmas",
                kind: "catholic"
            }
        ]);
    }

    function test_same() {
        verify(C.same(day(2026, 1, 2), day(2026, 1, 2)));
        verify(!C.same(day(2026, 1, 2), day(2026, 2, 2)));
        verify(!C.same(null, day(2026, 2, 2)));
    }
}
