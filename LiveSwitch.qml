import QtQuick
import qs.sdk

PluginSwitch {
    id: root

    required property var main
    property bool on: false

    checked: on
    onOnChanged: checked = on

    Connections {
        target: root.main

        function onNetChanged() { root.checked = root.on; }
    }
}
