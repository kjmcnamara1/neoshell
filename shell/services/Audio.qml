pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "volume.js" as Volume

// Default sink/source volume and mute, owned by Pipewire.
// nsh audio up|down <step> | mute | micMute
Singleton {
    id: root

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource

    function up(step: int): void {
        if (sink?.audio)
            sink.audio.volume = Volume.step(sink.audio.volume, step);
    }

    function down(step: int): void {
        up(-step);
    }

    function mute(): void {
        if (sink?.audio)
            sink.audio.muted = !sink.audio.muted;
    }

    function micMute(): void {
        if (source?.audio)
            source.audio.muted = !source.audio.muted;
    }

    // Binds the nodes so their audio properties are live.
    PwObjectTracker {
        objects: [root.sink, root.source]
    }

    IpcHandler {
        target: "audio"

        function up(step: int): void {
            root.up(step);
        }
        function down(step: int): void {
            root.down(step);
        }
        function mute(): void {
            root.mute();
        }
        function micMute(): void {
            root.micMute();
        }
    }
}
