pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.config
import qs.theme
import qs.components
import qs.services
import "dashnav.js" as DashNav

// Glass dashboard dropping from the top centre of the focused output, below the
// bar. Keyboard focus model in dashnav.js; each tab is a DashTab in tabs/.
// nsh dashboard toggle | open <overview|calendar|weather|media|ai> | close
// The bar's clock/weather/AI widgets ask for it through ShellState.dashboardRequested.
Scope {
    id: root

    property bool shown: false
    property ShellScreen screen: null
    property var nav: DashNav.idle()
    readonly property var tabs: [
        {
            id: "overview",
            title: "Overview",
            glyph: 0xF0570,
            enterable: true,
            component: overviewTab
        },
        {
            id: "calendar",
            title: "Calendar",
            glyph: 0xF00ED,
            enterable: true,
            component: calendarTab
        },
        {
            id: "notifications",
            title: "Notifications",
            glyph: 0xF009A,
            enterable: true,
            component: notificationsTab
        },
        {
            id: "weather",
            title: "Weather",
            glyph: 0xF0599,
            enterable: false,
            component: weatherTab
        },
        {
            id: "media",
            title: "Media",
            glyph: 0xF075A,
            enterable: true,
            component: mediaTab
        },
        {
            id: "ai",
            title: "AI",
            glyph: 0xF06A9,
            enterable: true,
            component: aiTab
        }
    ]
    readonly property var navCtx: ({
            count: tabs.length,
            enterable: tabs.map(t => t.enterable)
        })
    property DashTab current: null

    function open(id: string): void {
        const i = DashNav.indexOf(tabs, id);
        nav = DashNav.select(i < 0 ? nav.tab : i, navCtx);
        if (!shown)
            screen = Niri.focusedScreen();
        shown = true;
    }

    function close(): void {
        shown = false;
    }

    // Overview cards jump to a tab.
    function goTo(id: string): void {
        const i = DashNav.indexOf(tabs, id);
        if (i >= 0)
            nav = DashNav.select(i, navCtx);
    }

    function step(action: string): void {
        const r = DashNav.step(nav, action, navCtx);
        nav = r.state;
        if (!r.effect)
            return;
        if (r.effect.type === "close")
            close();
        else if (!current)
            return;
        else if (r.effect.type === "enter")
            current.enter();
        else if (r.effect.type === "leave")
            current.leave();
        else if (r.effect.type === "key")
            current.key(r.effect.action, r.effect.inner);
    }

    Connections {
        function onDashboardRequested(tab: string): void {
            root.open(tab);
        }

        target: ShellState
    }

    IpcHandler {
        function toggle(): void {
            if (root.shown)
                root.close();
            else
                ShellState.dashboardRequested("");
        }

        function open(tab: string): void {
            ShellState.dashboardRequested(tab);
        }

        function close(): void {
            root.close();
        }

        target: "dashboard"
    }

    Component {
        id: overviewTab

        OverviewTab {
            dash: root
        }
    }

    Component {
        id: calendarTab

        CalendarTab {
            dash: root
        }
    }

    Component {
        id: weatherTab

        WeatherTab {
            dash: root
        }
    }

    Component {
        id: notificationsTab

        NotificationsTab {
            dash: root
        }
    }

    Component {
        id: mediaTab

        MediaTab {
            dash: root
        }
    }

    Component {
        id: aiTab

        AiTab {
            dash: root
        }
    }

    LazyLoader {
        active: root.shown

        GlassWindow {
            id: win

            module: "dashboard"
            glass: panel
            screen: root.screen
            anchors.top: true
            margins.top: Config.get("dashboard.gap", 8) // qmllint disable missing-property
            implicitWidth: Math.min((screen ? screen.width : 1920) - 40, Config.get("dashboard.width", 960)) // qmllint disable missing-property
            implicitHeight: Config.get("dashboard.height", 600)
            // Respect the bar's exclusive zone (sits below it) without reserving one.
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: 0
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            VimNavCore {
                id: vimNav

                counts: false
                tables: ({
                        normal: Object.assign({}, Config.get("keys.normal", {}), Config.get("keys.notifications", {}), Config.get("keys.dashboard", {}))
                    })
                Component.onCompleted: reset()
                onCloseRequested: root.step("close")
                onAction: (name, count) => {
                    if (name === "help")
                        hints.expanded = !hints.expanded;
                    else
                        root.step(name);
                }
            }

            GlassPanel {
                id: panel

                anchors.fill: parent
                padding: 18

                Item {
                    anchors.fill: parent
                    focus: true
                    Keys.onPressed: event => vimNav.handle(event)
                }

                Row {
                    id: strip

                    spacing: 6

                    Repeater {
                        model: root.tabs

                        Rectangle {
                            id: tabChip

                            required property var modelData
                            required property int index
                            readonly property bool active: root.nav.tab === index

                            width: chipRow.implicitWidth + 24
                            height: 32
                            radius: 8
                            color: active ? Qt.alpha(Theme.accent, root.nav.level === "tabs" ? 0.28 : 0.12) : "transparent"
                            border.width: active && root.nav.level === "tabs" ? 1 : 0
                            border.color: Theme.accent

                            Row {
                                id: chipRow

                                anchors.centerIn: parent
                                spacing: 8

                                DashText {
                                    text: String(tabChip.index + 1)
                                    color: Theme.muted
                                    size: -2
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                DashText {
                                    text: String.fromCodePoint(tabChip.modelData.glyph)
                                    color: tabChip.active ? Theme.accent : Theme.muted
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                DashText {
                                    text: tabChip.modelData.title
                                    color: tabChip.active ? Theme.fg : Theme.muted
                                    font.bold: tabChip.active
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.nav = DashNav.select(tabChip.index, root.navCtx)
                            }
                        }
                    }
                }

                Loader {
                    id: body

                    anchors.top: strip.bottom
                    anchors.topMargin: 14
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: hints.top
                    anchors.bottomMargin: 10
                    sourceComponent: root.tabs[root.nav.tab].component
                    onLoaded: root.current = item as DashTab
                }

                KeyHints {
                    id: hints

                    nav: vimNav
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    items: (root.nav.level === "tabs" ? [
                                {
                                    action: "left",
                                    label: "tab"
                                },
                                {
                                    action: "right",
                                    label: "tab"
                                },
                            ].concat(root.tabs[root.nav.tab].enterable ? [
                                    {
                                        action: "activate",
                                        label: "enter"
                                    }
                                ] : []) : []).concat(root.current ? root.current.hints : []).concat([
                        {
                            action: "close",
                            label: root.nav.level === "tabs" ? "close" : "back"
                        },
                        {
                            action: "help",
                            label: "keys"
                        }
                    ])
                }
            }
        }
    }
}
