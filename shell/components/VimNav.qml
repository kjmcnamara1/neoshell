import QtQuick
import qs.config

// VimNavCore bound to the user's [keys] tables from config.toml.
VimNavCore {
    tables: Config.get("keys", ({}))
}
