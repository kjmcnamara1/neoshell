pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.bar.widgets

// Widget registry: `[bar]` section ids → components. Adding a widget
// is one file in widgets/ plus one line here.
QtObject {
    id: registry

    property var bar: null

    property Component battery: BatteryWidget {
        bar: registry.bar
    }
    property Component vpn: VpnWidget {
        bar: registry.bar
    }
    property Component tailscale: TailscaleWidget {
        bar: registry.bar
    }
    property Component updates: UpdatesWidget {
        bar: registry.bar
    }
    property Component mic: MicWidget {
        bar: registry.bar
    }
    property Component camera: CameraWidget {
        bar: registry.bar
    }
    property Component logo: LogoWidget {
        bar: registry.bar
    }
    property Component workspaces: WorkspacesWidget {
        bar: registry.bar
    }
    property Component title: TitleWidget {
        bar: registry.bar
    }
    property Component clock: ClockWidget {
        bar: registry.bar
    }
    property Component weather: WeatherWidget {
        bar: registry.bar
    }
    property Component media: MediaWidget {
        bar: registry.bar
    }
    property Component idle: IdleWidget {
        bar: registry.bar
    }
    property Component shortcuts: ShortcutsWidget {
        bar: registry.bar
    }
    property Component capslock: CapsLockWidget {
        bar: registry.bar
    }
    property Component windows: WindowsWidget {
        bar: registry.bar
    }
    property Component tray: TrayWidget {
        bar: registry.bar
    }
    property Component ai: AiWidget {
        bar: registry.bar
    }
    property Component cpu: CpuWidget {
        bar: registry.bar
    }
    property Component mem: MemWidget {
        bar: registry.bar
    }
    property Component network: NetworkWidget {
        bar: registry.bar
    }
    property Component bluetooth: BluetoothWidget {
        bar: registry.bar
    }
    property Component audio: AudioWidget {
        bar: registry.bar
    }
    property Component nightlight: NightlightWidget {
        bar: registry.bar
    }
    property Component notifications: NotificationsWidget {
        bar: registry.bar
    }

    function get(id: string): Component {
        const c = registry[id];
        if (c && typeof c.createObject === "function")
            return c;
        console.warn("bar: unknown widget", id);
        return null;
    }
}
