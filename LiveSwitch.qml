import QtQuick
import qs.sdk

PluginSwitch {
    id: root

    required property var main
    property bool on: false
    property bool filled: false

    checked: on
    accentColor: filled ? main.plugin.theme.crust : main.plugin.theme.mauve
    handleColor: filled ? main.plugin.theme.mauve : main.plugin.theme.crust
    onOnChanged: checked = on

    Connections {
        target: root.main

        function onNetChanged() { root.checked = root.on; }
    }
}
