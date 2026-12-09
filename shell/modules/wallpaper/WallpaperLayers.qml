pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.components
import qs.services
import "../../services/wallpaper.js" as W

// Per screen: `neoshell:wallpaper` (Background layer, crossfades on change;
// blurred a little while the screen's active workspace has windows and more
// while the overview is open, `[wallpaper] windowBlur`/`overviewBlur`) and, on
// niri, `neoshell:backdrop`, the blurred copy niri places behind the overview
// (niri/layer-rules.kdl: place-within-backdrop). umbriel stacks it under the
// wallpaper, where it is never seen.
Scope {
    id: root

    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen

            required property ShellScreen modelData
            readonly property string path: Wallpaper.pathFor(modelData.name)
            readonly property var activeWs: Compositor.outputWorkspaces(modelData.name).find(ws => ws.is_active)
            readonly property real blur: Compositor.overviewOpen ? Config.get("wallpaper.overviewBlur", 1.0) : activeWs && activeWs.occupied ? Config.get("wallpaper.windowBlur", 0.25) : 0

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
                    id: crossfade

                    anchors.fill: parent
                    path: perScreen.path
                    visible: false
                }

                MultiEffect {
                    anchors.fill: parent
                    source: crossfade
                    blurEnabled: blur > 0
                    blur: perScreen.blur
                    blurMax: 64
                    autoPaddingEnabled: false

                    Behavior on blur {
                        NumberAnimation {
                            duration: Theme.dur(250)
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            PanelWindow {
                screen: perScreen.modelData
                visible: Config.get("wallpaper.backdrop", true) && !Compositor.umbriel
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
