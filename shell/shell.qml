//@ pragma UseQApplication
//@ pragma IconTheme Papirus
import QtQuick
import Quickshell
import qs.config
import qs.services
import qs.modules.shell
import qs.modules.demo
import qs.modules.osd
import qs.modules.bar
import qs.modules.launcher
import qs.modules.screenshot
import qs.modules.colorpicker
import qs.modules.windowinfo
import qs.modules.powermenu
import qs.modules.pkginfo
import qs.modules.wallpaper
import qs.modules.outputs
import qs.modules.notifications
import qs.modules.lock
import qs.modules.idle
import qs.modules.polkit

ShellRoot {
    // Singletons are created on first use; these own IPC targets (audio,
    // brightness, location, weather, ai, clipboard, wallpaper, theme, gamma,
    // outputs, notifications, idle, privacy, updates, tailscale, vpn, reminders,
    // shortcuts), so create them even when no module uses them.
    // MediaStreams has no IPC; it must run to learn player/stream pairs before the media popup opens.
    readonly property var services: [Audio, MediaStreams, Brightness, Location, Weather, Ai, Clipboard, Wallpaper, Theming, Gamma, Outputs, Notifs, Idle, Privacy, Updates, Tailscale, Vpn, Reminders, PowerAuto, Compositor]

    ShellIpc {}

    LazyLoader {
        active: Config.get("modules.osd.enabled", true)

        Osd {}
    }

    LazyLoader {
        active: Config.get("modules.bar.enabled", true)

        Bar {}
    }

    LazyLoader {
        active: Config.get("modules.launcher.enabled", true)

        Launcher {}
    }

    LazyLoader {
        active: Config.get("modules.screenshot.enabled", true)

        Screenshot {}
    }

    LazyLoader {
        active: Config.get("modules.colorpicker.enabled", true)

        ColorPicker {}
    }

    LazyLoader {
        active: Config.get("modules.windowinfo.enabled", true)

        WindowInfo {}
    }

    LazyLoader {
        active: Config.get("modules.powermenu.enabled", true)

        PowerMenu {}
    }

    // Package details for the updates popup (`nsh updates info`).
    PkgInfo {}

    // Always loaded: history and DND work without the daemon; the D-Bus server
    // itself is gated on [modules.notifications] enabled (Notifs).
    Notifications {}

    LazyLoader {
        active: Config.get("modules.wallpaper.enabled", false)

        WallpaperLayers {}
    }

    // The picker works with or without the wallpaper module (it sets state).
    Carousel {}

    LazyLoader {
        active: Config.get("modules.outputs.enabled", true)

        OutputsSwitcher {}
    }

    LazyLoader {
        active: Config.get("modules.outputs.enabled", true)

        OutputsIdentify {}
    }

    // Off until cutover (DMS locks now); lock/idle/polkit are tested nested.
    LazyLoader {
        active: Config.get("modules.lock.enabled", false)

        Lock {}
    }

    // Idle stages run in the Idle service (gated on the same flag); this is the
    // dim stage's overlay.
    LazyLoader {
        active: Config.get("modules.idle.enabled", false)

        DimOverlay {}
    }

    // Off by default: DMS is the session's polkit agent (one per session).
    LazyLoader {
        active: Config.get("modules.polkit.enabled", false)

        Polkit {}
    }

    LazyLoader {
        active: Config.get("modules.demo.enabled", false)

        Demo {}
    }
}
