pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.config

// Microphone and camera use, each with its own soft kill switch.
// In use: a PipeWire capture stream that is not a monitor or meter (mic), or
// any of our processes holding /dev/video* (camera; fuser, every 3 s).
// Mic blocked (ShellState `privacyMic`): every audio source is kept muted;
// unblocking unmutes only what blocking muted. Camera blocked (`privacyCamera`):
// WirePlumber's camera monitors are switched off (a drop-in plus a WirePlumber
// restart; audio drops for a moment). Apps that open /dev/video* themselves
// are not stopped; that needs root.
// nsh privacy mic <bool> | camera <bool> | toggleMic | toggleCamera | status
Singleton {
    id: root

    readonly property var captureStreams: Pipewire.nodes.values.filter(n => n.isStream && !n.isSink && n.audio) // qmllint disable missing-property
    // Not monitors (cava, sink meters) and not peak meters (stream.monitor:
    // Quickshell's own level bars, pavucontrol).
    readonly property var micStreams: captureStreams.filter(n => n.ready && n.properties["stream.capture.sink"] !== "true" && n.properties["stream.monitor"] !== "true" && !String(n.properties["media.class"] || "").includes("Video"))
    readonly property var sources: Pipewire.nodes.values.filter(n => !n.isStream && !n.isSink && n.audio) // qmllint disable missing-property
    readonly property bool micInUse: micStreams.length > 0
    property bool cameraInUse: false
    readonly property bool micBlocked: ShellState.get("privacyMic", false) === true
    readonly property bool cameraBlocked: ShellState.get("privacyCamera", false) === true
    readonly property string dropIn: Paths.home + "/.config/wireplumber/wireplumber.conf.d/90-neoshell-privacy.conf"
    // Names of apps using the mic (for the tooltip line in the popup).
    readonly property var micApps: micStreams.map(n => n.properties["application.name"] || n.name)

    function setMic(on: bool): void {
        if (on === micBlocked)
            return;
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
        ShellState.set("privacyMic", on ? true : null);
    }

    function setCamera(on: bool): void {
        if (on === cameraBlocked)
            return;
        ShellState.set("privacyCamera", on ? true : null);
        camera.running = true;
    }

    PwObjectTracker {
        objects: root.captureStreams.concat(root.sources)
    }

    // Keep sources muted while blocked (new devices, apps unmuting).
    Timer {
        running: root.micBlocked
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

        command: ["sh", "-c", root.cameraBlocked ? 'mkdir -p "$(dirname "$1")" && printf "%s\\n" "# Written by neoshell (privacy block); removed when unblocked." "wireplumber.profiles = { main = { monitor.v4l2 = disabled, monitor.libcamera = disabled } }" > "$1" && systemctl --user restart wireplumber' : 'if [ -e "$1" ]; then rm -f "$1" && systemctl --user restart wireplumber; fi', "sh", root.dropIn]
        onExited: code => {
            if (code !== 0)
                console.warn("privacy: camera", root.cameraBlocked ? "block" : "unblock", "failed:", code);
        }
    }

    IpcHandler {
        target: "privacy"

        function mic(on: bool): void {
            root.setMic(on);
        }
        function camera(on: bool): void {
            root.setCamera(on);
        }
        function toggleMic(): void {
            root.setMic(!root.micBlocked);
        }
        function toggleCamera(): void {
            root.setCamera(!root.cameraBlocked);
        }
        function status(): string {
            return JSON.stringify({
                mic: root.micInUse,
                camera: root.cameraInUse,
                micBlocked: root.micBlocked,
                cameraBlocked: root.cameraBlocked,
                apps: root.micApps
            });
        }
    }
}
