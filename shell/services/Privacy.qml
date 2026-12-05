pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.config

// Microphone / camera use and a soft kill switch.
// In use: a PipeWire capture stream that is not a monitor or meter, or
// any of our processes holding /dev/video* (fuser, every 3 s).
// Blocked (ShellState `privacyBlock`, survives restarts): every audio source
// is kept muted, and with [privacy] blockCamera WirePlumber's camera monitors
// are switched off (a drop-in plus a WirePlumber restart). Apps that open
// /dev/video* themselves are not stopped; that needs root.
// nsh privacy block <bool> | toggle | status
Singleton {
    id: root

    readonly property var captureStreams: Pipewire.nodes.values.filter(n => n.isStream && !n.isSink && n.audio) // qmllint disable missing-property
    // Not monitors (cava, sink meters) and not peak meters (stream.monitor:
    // Quickshell's own level bars, pavucontrol).
    readonly property var micStreams: captureStreams.filter(n => n.ready && n.properties["stream.capture.sink"] !== "true" && n.properties["stream.monitor"] !== "true" && !String(n.properties["media.class"] || "").includes("Video"))
    readonly property var sources: Pipewire.nodes.values.filter(n => !n.isStream && !n.isSink && n.audio) // qmllint disable missing-property
    readonly property bool micInUse: micStreams.length > 0
    property bool cameraInUse: false
    readonly property bool inUse: micInUse || cameraInUse
    readonly property bool blocked: ShellState.get("privacyBlock", false) === true
    readonly property bool blockCamera: Config.get("privacy.blockCamera", true)
    readonly property string dropIn: Paths.home + "/.config/wireplumber/wireplumber.conf.d/90-neoshell-privacy.conf"
    // Names of apps using the mic (for the tooltip line in the popup).
    readonly property var micApps: micStreams.map(n => n.properties["application.name"] || n.name)

    function setBlocked(on: bool): void {
        if (on === blocked)
            return;
        // Unblocking unmutes only what blocking muted.
        if (on) {
            ShellState.set("privacyPremuted", sources.filter(s => s.audio && s.audio.muted).map(s => s.name));
            for (const s of sources)
                if (s.audio)
                    s.audio.muted = true;
        } else {
            const keep = ShellState.get("privacyPremuted", []);
            for (const s of sources)
                if (s.audio && keep.indexOf(s.name) < 0)
                    s.audio.muted = false;
            ShellState.set("privacyPremuted", null);
        }
        ShellState.set("privacyBlock", on ? true : null);
        if (blockCamera)
            camera.running = true;
    }

    PwObjectTracker {
        objects: root.captureStreams.concat(root.sources)
    }

    // Keep sources muted while blocked (new devices, apps unmuting).
    Timer {
        running: root.blocked
        repeat: true
        interval: 1000
        onTriggered: {
            for (const s of root.sources)
                if (s.audio && !s.audio.muted)
                    s.audio.muted = true;
        }
    }

    Timer {
        running: true
        repeat: true
        triggeredOnStart: true
        interval: 3000
        onTriggered: fuser.running = true
    }

    Process {
        id: fuser

        command: ["sh", "-c", "for d in /dev/video*; do [ -e \"$d\" ] && fuser -s \"$d\" 2>/dev/null && exit 0; done; exit 1"]
        onExited: code => root.cameraInUse = code === 0
    }

    // Write or remove the WirePlumber drop-in, then restart WirePlumber.
    Process {
        id: camera

        command: ["sh", "-c", root.blocked ? 'mkdir -p "$(dirname "$1")" && printf "%s\\n" "# Written by neoshell (privacy block); removed when unblocked." "wireplumber.profiles = { main = { monitor.v4l2 = disabled, monitor.libcamera = disabled } }" > "$1" && systemctl --user restart wireplumber' : 'if [ -e "$1" ]; then rm -f "$1" && systemctl --user restart wireplumber; fi', "sh", root.dropIn]
        onExited: code => {
            if (code !== 0)
                console.warn("privacy: camera", root.blocked ? "block" : "unblock", "failed:", code);
        }
    }

    IpcHandler {
        target: "privacy"

        function block(on: bool): void {
            root.setBlocked(on);
        }
        function toggle(): void {
            root.setBlocked(!root.blocked);
        }
        function status(): string {
            return JSON.stringify({
                mic: root.micInUse,
                camera: root.cameraInUse,
                blocked: root.blocked,
                apps: root.micApps
            });
        }
    }
}
