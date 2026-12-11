import QtQuick
import QtTest
import "../../shell/services/weather.js" as W

TestCase {
    name: "Weather"

    // Trimmed Open-Meteo forecast: hourly from local midnight, current at 01:15.
    readonly property var forecast: ({
            latitude: 52.52,
            longitude: 13.42,
            current: {
                time: "2026-12-04T01:15",
                temperature_2m: 3.4,
                apparent_temperature: -0.2,
                weather_code: 61,
                is_day: 0,
                wind_speed_10m: 14.8,
                relative_humidity_2m: 91
            },
            hourly: {
                time: ["2026-12-04T00:00", "2026-12-04T01:00", "2026-12-04T02:00", "2026-12-04T03:00"],
                temperature_2m: [3.9, 3.5, 3.1, 2.8],
                weather_code: [3, 61, 63, 2],
                precipitation_probability: [20, 65, null, 10]
            },
            daily: {
                time: ["2026-12-04", "2026-12-05"],
                weather_code: [63, 0],
                temperature_2m_max: [5.1, 4.0],
                temperature_2m_min: [1.2, -2.5],
                precipitation_probability_max: [80, 0]
            }
        })

    function test_parseLocationIpapi() {
        compare(W.parseLocation(JSON.stringify({
            ip: "203.0.113.7",
            city: "Berlin",
            latitude: 52.5244,
            longitude: 13.4105
        })), {
            lat: 52.52,
            lon: 13.41,
            city: "Berlin"
        });
    }

    function test_parseLocationIpApi() {
        compare(W.parseLocation(JSON.stringify({
            status: "success",
            city: "Dublin",
            lat: 53.3498,
            lon: -6.2603
        })), {
            lat: 53.35,
            lon: -6.26,
            city: "Dublin"
        });
    }

    function test_parseLocationErrors() {
        compare(W.parseLocation('{"error": true, "reason": "RateLimited"}').error, "RateLimited");
        compare(W.parseLocation('{"status": "fail", "message": "reserved range"}').error, "reserved range");
        verify(W.parseLocation("").error);
        verify(W.parseLocation("<html>502</html>").error);
        verify(W.parseLocation("[1, 2]").error);
        verify(W.parseLocation("null").error);
        verify(W.parseLocation('{"city": "Nowhere"}').error);
        verify(W.parseLocation('{"lat": 123, "lon": 5}').error);
        // A missing city is not an error.
        compare(W.parseLocation('{"lat": "1.005", "lon": 2}').city, "");
    }

    function test_parseForecast() {
        const r = W.parseForecast(JSON.stringify(forecast));
        compare(r.error, undefined);
        compare([r.current.temp, r.current.apparent, r.current.code, r.current.isDay, r.current.wind, r.current.humidity], [3.4, -0.2, 61, false, 14.8, 91]);
        verify(isNaN(r.current.pressure), "fields the response lacks read as NaN");
        // Starts at the current hour, a null probability reads as 0.
        compare(r.hourly.length, 3);
        compare(r.hourly[0], {
            time: "2026-12-04T01:00",
            temp: 3.5,
            code: 61,
            isDay: true,
            precipProb: 65
        });
        compare(r.hourly[1].precipProb, 0);
        compare(r.daily, [
            {
                date: "2026-12-04",
                min: 1.2,
                max: 5.1,
                code: 63,
                precipProb: 80,
                sunrise: "",
                sunset: ""
            },
            {
                date: "2026-12-05",
                min: -2.5,
                max: 4.0,
                code: 0,
                precipProb: 0,
                sunrise: "",
                sunset: ""
            }
        ]);
    }

    function test_parseForecastCaps() {
        const f = JSON.parse(JSON.stringify(forecast));
        f.current.time = "2026-12-04T00:00";
        f.hourly.time = [];
        f.daily.time = [];
        for (let i = 0; i < 100; i++)
            f.hourly.time.push(new Date(Date.UTC(2026, 11, 4, i)).toISOString().slice(0, 16));
        for (let i = 0; i < 20; i++)
            f.daily.time.push(new Date(Date.UTC(2026, 11, 4 + i)).toISOString().slice(0, 10));
        const r = W.parseForecast(JSON.stringify(f));
        compare(r.hourly.length, 72);
        compare(r.hourly[71].time, "2026-12-06T23:00");
        compare(r.daily.length, 14);
    }

    function test_parseForecastErrors() {
        compare(W.parseForecast('{"error": true, "reason": "Latitude must be in range of -90 to 90°."}').error, "Latitude must be in range of -90 to 90°.");
        compare(W.parseForecast("").error, "no response");
        verify(W.parseForecast("{truncated").error);
        verify(W.parseForecast('{"current": {}}').error);
        const f = JSON.parse(JSON.stringify(forecast));
        f.current.temperature_2m = null;
        verify(W.parseForecast(JSON.stringify(f)).error);
        const g = JSON.parse(JSON.stringify(forecast));
        delete g.daily;
        verify(W.parseForecast(JSON.stringify(g)).error);
    }

    function test_forecastUrl() {
        const metric = W.forecastUrl(52.524, 13.4105, "metric");
        verify(metric.startsWith("https://api.open-meteo.com/v1/forecast?latitude=52.52&longitude=13.41&"));
        verify(metric.indexOf("timezone=auto") > 0);
        verify(metric.indexOf("fahrenheit") < 0);
        const imperial = W.forecastUrl(52.52, 13.41, "imperial");
        verify(imperial.indexOf("temperature_unit=fahrenheit") > 0);
        verify(imperial.indexOf("wind_speed_unit=mph") > 0);
    }

    function test_backoff() {
        compare(W.backoff(1, 30000, 1800000), 30000);
        compare(W.backoff(2, 30000, 1800000), 60000);
        compare(W.backoff(6, 30000, 1800000), 960000);
        compare(W.backoff(7, 30000, 1800000), 1800000);
        compare(W.backoff(50, 30000, 1800000), 1800000);
    }

    function test_describeAndIcon() {
        compare(W.describe(0), "Clear sky");
        compare(W.describe(95), "Thunderstorm");
        compare(W.describe(42), "Unknown");
        compare(W.icon(0, true), "");
        compare(W.icon(0, false), "");
        compare(W.icon(3, false), ""); // no night variant
        compare(W.icon(42, true), "");
    }

    function test_tone() {
        compare(W.tone(0, true), "sun");
        compare(W.tone(1, false), "moon");
        compare(W.tone(3, true), "cloud");
        compare(W.tone(48, true), "fog");
        compare(W.tone(61, true), "rain");
        compare(W.tone(81, true), "rain");
        compare(W.tone(75, true), "snow");
        compare(W.tone(86, true), "snow");
        compare(W.tone(95, true), "storm");
    }

    function test_parts() {
        compare(W.parts(0, true), {
            back: "sun",
            cloud: "",
            precip: ""
        });
        compare(W.parts(0, false), {
            back: "moon",
            cloud: "",
            precip: ""
        });
        compare(W.parts(2, true), {
            back: "sun",
            cloud: "single",
            precip: ""
        });
        compare(W.parts(3, true), {
            back: "",
            cloud: "double",
            precip: ""
        });
        compare(W.parts(45, false), {
            back: "moon",
            cloud: "",
            precip: "fog"
        });
        compare(W.parts(53, true), {
            back: "",
            cloud: "single",
            precip: "drizzle"
        });
        compare(W.parts(66, true), {
            back: "",
            cloud: "single",
            precip: "sleet"
        });
        compare(W.parts(61, true), {
            back: "",
            cloud: "single",
            precip: "rain"
        });
        compare(W.parts(75, true), {
            back: "",
            cloud: "single",
            precip: "snow"
        });
        compare(W.parts(80, true), {
            back: "sun",
            cloud: "single",
            precip: "rain"
        });
        compare(W.parts(85, false), {
            back: "moon",
            cloud: "single",
            precip: "snow"
        });
        compare(W.parts(95, true), {
            back: "",
            cloud: "single",
            precip: "storm"
        });
        compare(W.parts(99, true), {
            back: "",
            cloud: "single",
            precip: "hail"
        });
        compare(W.parts(42, true), {
            back: "",
            cloud: "single",
            precip: ""
        });
    }

    function test_compass_smooth() {
        compare(W.compass(0), "N");
        compare(W.compass(359), "N");
        compare(W.compass(90), "E");
        compare(W.compass(225), "SW");
        compare(W.compass(NaN), "");
        const seg = W.smooth([
            {
                x: 0,
                y: 0
            },
            {
                x: 10,
                y: 10
            },
            {
                x: 20,
                y: 0
            }
        ]);
        compare(seg.length, 2);
        compare([seg[0].x, seg[0].y, seg[1].x, seg[1].y], [10, 10, 20, 0]);
        compare(seg[0].c1x, 10 / 6, "first control point uses the clamped previous point");
        compare(seg[0].c2y, 10, "flat tangent at the peak");
        compare(W.smooth([
            {
                x: 0,
                y: 0
            }
        ]), []);
    }

    function test_geocode() {
        verify(W.geocodeUrl(" São Paulo ").endsWith("&name=S%C3%A3o%20Paulo"));
        const r = W.parseGeocode(JSON.stringify({
            results: [
                {
                    name: "Paris",
                    admin1: "Île-de-France",
                    country: "France",
                    latitude: 48.85341,
                    longitude: 2.3488,
                    timezone: "Europe/Paris"
                },
                {
                    name: "Paris",
                    admin1: "Texas",
                    country: "United States",
                    latitude: 33.66,
                    longitude: -95.55
                },
                {
                    name: "Bad"
                },
                {
                    name: "Monaco",
                    admin1: "Monaco",
                    country: "Monaco",
                    latitude: 43.7,
                    longitude: 7.4
                }
            ]
        }));
        compare(r.length, 3);
        compare(r[0], {
            name: "Paris",
            label: "Paris, Île-de-France, France",
            lat: 48.85,
            lon: 2.35,
            timezone: "Europe/Paris"
        });
        compare(r[1].timezone, "");
        compare(r[2].label, "Monaco", "duplicate parts collapse");
        compare(W.parseGeocode("{}"), []);
        verify(W.parseGeocode("nope").error);
    }

    function test_atOffset() {
        const d = new Date(Date.UTC(2026, 11, 5, 12, 0, 0));
        const shifted = W.atOffset(d, 3600); // 13:00 at UTC+1
        compare([shifted.getHours(), shifted.getMinutes()], [13, 0]);
        compare(W.atOffset(d, null), d);
        compare(W.atOffset(d, -5 * 3600).getHours(), 7);
    }

    function test_moonPhase() {
        const cases = [["2026-01-03", "\uE39B", "Full moon"], ["2026-01-18", "\uE38D", "New moon"], ["2026-12-09", "\uE38D", "New moon"], ["2026-12-11", "\uE38F", "Waxing crescent"], ["2026-12-24", "\uE39B", "Full moon"], ["2026-12-31", "\uE3A2", "Last quarter"]];
        for (const c of cases) {
            const m = W.moonPhase(c[0]);
            verify(m !== null, c[0]);
            compare(m.glyph, c[1], c[0]);
            compare(m.name, c[2], c[0]);
            verify(m.phase >= 0 && m.phase < 1, c[0]);
        }
        compare(W.moonPhase("1999-12-22").name, "Full moon");
        compare(W.moonPhase(""), null);
        compare(W.moonPhase("not-a-date"), null);
        compare(W.moonPhase(null), null);
    }
}
