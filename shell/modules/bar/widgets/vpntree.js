.pragma library

// Rows of the VPN popup's country > city > server tree (pure;
// tests/qml/tst_vpntree.qml).
//   countries: [{code, name, cities: [{name, servers: [{name, load, p2p, tor}]}]}]
//   q: lower-case filter ("" = none): matches a country name or code, a city
//      or a server name. A matching country shows all its cities, a matching
//      city all its servers; a server match shows only the matching servers.
//   openNodes: {key: bool}. A node without an entry is open when something
//      below it matches the filter, else closed.
// Row: {kind, key, depth, value, label, open, expandable, count, parent, load, p2p, tor}
function rows(countries, q, openNodes) {
    const hit = s => s.toLowerCase().includes(q);
    const out = [];
    for (const c of countries) {
        const cSelf = q === "" || hit(c.name) || hit(c.code);
        const cities = c.cities.map(city => {
            const self = q !== "" && hit(city.name);
            const below = q !== "" && city.servers.some(s => hit(s.name));
            return {
                city: city,
                self: self,
                below: below,
                servers: q === "" || cSelf || self ? city.servers : city.servers.filter(s => hit(s.name)),
                key: "y:" + c.code + "/" + city.name
            };
        });
        const matched = cities.some(y => y.self || y.below);
        if (q !== "" && !cSelf && !matched)
            continue;
        const cKey = "c:" + c.code;
        const cOpen = cKey in openNodes ? openNodes[cKey] : matched;
        out.push({
            kind: "country",
            key: cKey,
            depth: 0,
            value: c.code,
            label: c.name,
            open: cOpen,
            expandable: cities.length > 0,
            count: cities.length
        });
        if (!cOpen)
            continue;
        for (const y of cities) {
            if (q !== "" && !cSelf && !y.self && !y.below)
                continue;
            const yOpen = y.key in openNodes ? openNodes[y.key] : y.below;
            out.push({
                kind: "city",
                key: y.key,
                depth: 1,
                value: y.city.name,
                label: y.city.name,
                open: yOpen,
                expandable: y.city.servers.length > 0,
                count: y.city.servers.length,
                parent: cKey
            });
            if (!yOpen)
                continue;
            for (const s of y.servers)
                out.push({
                    kind: "server",
                    key: "s:" + s.name,
                    depth: 2,
                    value: s.name,
                    label: s.name,
                    open: false,
                    expandable: false,
                    load: s.load,
                    p2p: s.p2p,
                    tor: s.tor,
                    parent: y.key
                });
        }
    }
    return out;
}
