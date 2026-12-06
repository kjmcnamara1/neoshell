import QtQuick
import QtTest
import "../../shell/modules/pkginfo/pkginfo.js" as P

TestCase {
    name: "PkgInfo"

    function test_command() {
        compare(P.command("repo", "glibc"), ["yay", "-Sii", "glibc"]);
        compare(P.command("aur", "foo-bin"), ["yay", "-Sii", "foo-bin"]);
        compare(P.command("mise", "node"), ["mise", "tool", "node"]);
    }

    function test_parse_yay() {
        const rs = P.parse("Repository      : extra\nName            : opencode\nOptional Deps   : git: vcs [installed]\n                  ripgrep: search\nConflicts With  : None\n\n");
        compare(rs.length, 3);
        compare(rs[0].label, "Repository");
        compare(rs[0].value, "extra");
        compare(rs[2].label, "Optional Deps");
        compare(rs[2].value, "git: vcs [installed]\nripgrep: search");
    }

    function test_parse_mise() {
        const rs = P.parse("Backend:            aqua:anthropics/claude-code\nInstalled Versions: 2.1.0\nURL: https://example.com/a:b\n");
        compare(rs.length, 3);
        compare(rs[0].value, "aqua:anthropics/claude-code");
        compare(rs[2].value, "https://example.com/a:b");
    }

    function test_asText() {
        compare(P.asText([
            {
                label: "A",
                value: "1"
            },
            {
                label: "Long",
                value: "x\ny"
            }
        ]), "A:    1\nLong: x\n      y");
    }
}
