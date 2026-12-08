pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.config

// Remembers the power profile per power source: unplugging switches to the
// profile that was last active on battery, plugging in to the one last active
// on AC (ShellState `profileBattery` / `profileAc`, PowerProfile values).
// Off with `[power] rememberProfile = false`. A source with no memory yet keeps
// the current profile.
Singleton {
    id: root

    readonly property bool enabled: Config.get("power.rememberProfile", true)
    readonly property bool onBattery: UPower.onBattery
    readonly property int profile: PowerProfiles.profile
    // Set while we apply a remembered profile, so it is not saved as a choice.
    property bool applying: false
    function keyFor(battery: bool): string {
        return battery ? "profileBattery" : "profileAc";
    }

    function remember(): void {
        if (enabled && !applying)
            ShellState.set(keyFor(UPower.onBattery), profile);
    }

    function restore(): void {
        const want = ShellState.get(keyFor(UPower.onBattery), null);
        if (!enabled || want === null || want === profile)
            return;
        if (want === PowerProfile.Performance && !PowerProfiles.hasPerformanceProfile)
            return;
        applying = true;
        PowerProfiles.profile = want;
        applying = false;
    }

    onProfileChanged: remember()
    // The source flips before the profile does: switch, and the `applying`
    // guard keeps the old profile from being saved under the new source.
    onOnBatteryChanged: restore()

    Component.onCompleted: if (enabled && ShellState.get(keyFor(UPower.onBattery), null) === null)
        ShellState.set(keyFor(UPower.onBattery), profile)
}
