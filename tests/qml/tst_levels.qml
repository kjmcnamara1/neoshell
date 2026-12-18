import QtQuick
import QtTest
import "../../shell/services/ddcutil.js" as Ddc
import "../../shell/services/backlight.js" as Bl
import "../../shell/services/volume.js" as Volume

TestCase {
    name: "Levels"

    // Captured from `ddcutil detect --brief` on the owner's machine.
    readonly property string detect: "Display 1\n" + "   I2C bus:          /dev/i2c-3\n" + "   DRM connector:    card1-HDMI-A-1\n" + "   drm_connector_id: 142\n" + "   Monitor:          ACR:S241HL:LWVAA0018558\n" + "\n" + "Display 2\n" + "   I2C bus:          /dev/i2c-4\n" + "   DRM connector:    card1-DP-1\n" + "   drm_connector_id: 117\n" + "\n" + "Invalid display\n" + "   I2C bus:          /dev/i2c-6\n" + "   DRM connector:    card1-DP-3\n" + "   drm_connector_id: 134\n" + "\n"

    function test_parseDetect() {
        compare(Ddc.parseDetect(detect), {
            "HDMI-A-1": 3,
            "DP-1": 4
        });
    }

    function test_parseDetectEmpty() {
        compare(Ddc.parseDetect(""), {});
        compare(Ddc.parseDetect("No displays found.\n"), {});
    }

    function test_step() {
        compare(Ddc.step(50, 100, 5), 55);
        compare(Ddc.step(98, 100, 5), 100);
        compare(Ddc.step(2, 100, -5), 0);
        compare(Ddc.step(100, 255, -10), 75); // 10 % of a 255 range
    }

    function test_parseGetvcp() {
        compare(Ddc.parseGetvcp("VCP 10 C 95 100\n"), {
            value: 95,
            max: 100
        });
        compare(Ddc.parseGetvcp("VCP 10 ERR\n"), null);
        compare(Ddc.parseGetvcp("VCP 10 C 5 0\n"), null);
        compare(Ddc.parseGetvcp(""), null);
    }

    function test_parseBacklight() {
        compare(Bl.parse("amdgpu_bl1 65535 65535 "), {
            name: "amdgpu_bl1",
            value: 65535,
            max: 65535
        });
        compare(Bl.parse(""), null);
        compare(Bl.parse("intel_backlight 5 0 "), null);
        compare(Bl.parse("junk"), null);
    }

    function test_volumeStep() {
        compare(Volume.step(0.4, 5), 0.45);
        compare(Volume.step(Volume.step(0.4, 5), -5), 0.4);
        compare(Volume.step(0.97, 5), 1);
        compare(Volume.step(0.02, -5), 0);
        compare(Volume.step(1.01, 0), 1);
        // float drift from pipewire (cubic volumes) still lands on whole percent
        compare(Volume.step(0.39999998, 5), 0.45);
    }
}
