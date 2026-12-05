pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.components
import qs.services
import "../../services/wallpaper.js" as W

// Wallpaper picker: a glass strip of thumbnails on the focused screen
// (`nsh wallpaper toggleCarousel`). NORMAL-only VimNav: [keys.normal] plus
// [keys.carousel] (activate_alt = focused output only, from_wallpaper, random).
Scope {
    id: root

    LazyLoader {
        active: Wallpaper.carouselOpen

        GlassWindow {
            id: win

            readonly property int thumbH: Config.get("wallpaper.thumbHeight", 160)
            readonly property int thumbW: Math.round(thumbH * 16 / 9)

            module: "carousel"
            glass: panel
            shadow: Theme.shadow
            screen: Niri.focusedScreen()
            implicitWidth: Math.min((screen ? screen.width : 1920) - 80, 1600) + 2 * inset // qmllint disable missing-property
            implicitHeight: thumbH + 120 + 2 * inset
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            anchors.bottom: true
            margins.bottom: 60 - inset // qmllint disable missing-property

            function close(): void {
                Wallpaper.carouselOpen = false;
            }

            VimNavCore {
                id: vimNav

                tables: ({
                        normal: Object.assign({}, Config.get("keys.normal", {}), Config.get("keys.carousel", {}))
                    })
                Component.onCompleted: reset()
                onCloseRequested: win.close()
                onAction: (name, count) => {
                    const n = strip.count;
                    const cur = strip.currentIndex;
                    const path = n > 0 ? Wallpaper.images[cur] : "";
                    if (name === "right" || name === "down")
                        strip.currentIndex = W.clamp(cur + count, n);
                    else if (name === "left" || name === "up")
                        strip.currentIndex = W.clamp(cur - count, n);
                    else if (name === "half_down")
                        strip.currentIndex = W.clamp(cur + 5 * count, n);
                    else if (name === "half_up")
                        strip.currentIndex = W.clamp(cur - 5 * count, n);
                    else if (name === "first")
                        strip.currentIndex = 0;
                    else if (name === "last")
                        strip.currentIndex = n - 1;
                    else if (name === "activate" && path)
                        Wallpaper.setAll(path);
                    else if (name === "activate_alt" && path)
                        Wallpaper.setFocused(path);
                    else if (name === "random" && n > 0) {
                        const p = W.pick(Wallpaper.images, Wallpaper.focusedPath(), Math.random());
                        Wallpaper.setAll(p);
                        strip.currentIndex = W.clamp(Wallpaper.images.indexOf(p), n);
                    }
                    else if (name === "from_wallpaper")
                        ShellState.set("themeFromWallpaper", !Config.fromWallpaper);
                    else if (name === "help")
                        hints.expanded = !hints.expanded;
                }
            }

            GlassPanel {
                id: panel

                anchors.fill: parent
                anchors.margins: win.inset
                padding: 16

                Item {
                    focus: true
                    Keys.onPressed: event => vimNav.handle(event)
                }

                Column {
                    anchors.fill: parent
                    spacing: 10

                    Row {
                        width: parent.width
                        spacing: 12

                        Text {
                            text: "Wallpaper"
                            color: Theme.fg
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize + 1
                            font.bold: true
                        }

                        Text {
                            width: parent.width - 260
                            elide: Text.ElideMiddle
                            text: strip.count === 0 ? (Wallpaper.scanned ? "no images in " + Wallpaper.dirs.join(", ") : "scanning…") : (strip.currentIndex + 1) + "/" + strip.count + "  " + Wallpaper.images[strip.currentIndex].replace(/^.*\//, "")
                            color: Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 1
                        }

                        Text {
                            text: "theme: " + Theme.name + (Config.fromWallpaper ? " · from wallpaper" : "")
                            color: Config.fromWallpaper ? Theme.accent : Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize - 1
                        }
                    }

                    ListView {
                        id: strip

                        width: parent.width
                        height: win.thumbH + 8
                        orientation: ListView.Horizontal
                        spacing: 10
                        clip: true
                        model: Wallpaper.images
                        highlightMoveDuration: Theme.dur(180)
                        preferredHighlightBegin: width / 2 - win.thumbW / 2
                        preferredHighlightEnd: width / 2 + win.thumbW / 2
                        highlightRangeMode: ListView.ApplyRange
                        cacheBuffer: win.thumbW * 4
                        // The range only applies with a highlight item.
                        highlight: Item {}
                        Component.onCompleted: {
                            currentIndex = Math.max(0, Wallpaper.images.indexOf(Wallpaper.focusedPath()));
                            positionViewAtIndex(currentIndex, ListView.Center);
                        }

                        delegate: Item {
                            id: cell

                            required property string modelData
                            required property int index
                            readonly property bool current: ListView.isCurrentItem
                            readonly property bool applied: Wallpaper.focusedPath() === modelData

                            width: win.thumbW
                            height: win.thumbH + 8

                            Rectangle {
                                anchors.fill: parent
                                radius: 10
                                color: "transparent"
                                border.width: cell.current ? 3 : (cell.applied ? 1 : 0)
                                border.color: cell.current ? Theme.accent : Theme.accent2
                            }

                            Image {
                                anchors.fill: parent
                                anchors.margins: 4
                                source: W.fileUrl(cell.modelData)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: true
                                sourceSize.width: win.thumbW
                                sourceSize.height: win.thumbH
                                opacity: cell.current ? 1 : 0.7
                            }
                        }
                    }

                    KeyHints {
                        id: hints

                        nav: vimNav
                        width: parent.width
                        items: [
                            {
                                action: "left",
                                label: "prev"
                            },
                            {
                                action: "right",
                                label: "next"
                            },
                            {
                                action: "activate",
                                label: "set all"
                            },
                            {
                                action: "activate_alt",
                                label: "set this output"
                            },
                            {
                                action: "random",
                                label: "random"
                            },
                            {
                                action: "from_wallpaper",
                                label: "theme from wallpaper"
                            },
                            {
                                action: "close",
                                label: "close"
                            },
                            {
                                action: "help",
                                label: "all keys"
                            }
                        ]
                    }
                }
            }
        }
    }
}
