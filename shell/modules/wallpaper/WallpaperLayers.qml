pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.components
import qs.services
import "../../services/wallpaper.js" as W

// Per screen: `neoshell:wallpaper` (Background layer, crossfades on change) and
// `neoshell:backdrop`, the blurred copy niri places behind the overview
// (niri/layer-rules.kdl: place-within-backdrop).
Scope {
    id: root

    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen

            required property ShellScreen modelData
            readonly property string path: Wallpaper.pathFor(modelData.name)

            PanelWindow {
                screen: perScreen.modelData
                WlrLayershell.layer: WlrLayer.Background
                WlrLayershell.namespace: "neoshell:wallpaper"
                exclusionMode: ExclusionMode.Ignore
                color: "black"
                anchors {
                    top: true
                    bottom: true
                    left: true
                    right: true
                }

                Crossfade {
                    anchors.fill: parent
                    path: perScreen.path
                }
            }

            PanelWindow {
                screen: perScreen.modelData
                visible: Config.get("wallpaper.backdrop", true)
                WlrLayershell.layer: WlrLayer.Background
                WlrLayershell.namespace: "neoshell:backdrop"
                exclusionMode: ExclusionMode.Ignore
                color: "black"
                anchors {
                    top: true
                    bottom: true
                    left: true
                    right: true
                }

                BlurredWallpaper {
                    anchors.fill: parent
                    source: perScreen.path
                }
            }
        }
    }

    // Two images: the new one loads underneath, then fades in over the old.
    component Crossfade: Item {
        id: fade

        property string path: ""
        property bool frontIsA: true

        function load(): void {
            const back = frontIsA ? b : a;
            back.source = W.fileUrl(path);
        }

        onPathChanged: load()
        Component.onCompleted: load()

        Image {
            id: a

            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            sourceSize.width: fade.width
            sourceSize.height: fade.height
            opacity: fade.frontIsA ? 1 : 0
            onStatusChanged: if (status === Image.Ready && !fade.frontIsA)
                fade.frontIsA = true
            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.dur(600)
                }
            }
        }

        Image {
            id: b

            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            sourceSize.width: fade.width
            sourceSize.height: fade.height
            opacity: fade.frontIsA ? 0 : 1
            onStatusChanged: if (status === Image.Ready && fade.frontIsA)
                fade.frontIsA = false
            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.dur(600)
                }
            }
        }
    }
}
