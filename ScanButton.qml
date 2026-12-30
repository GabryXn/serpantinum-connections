import QtQuick
import qs.sdk

PluginIconButton {
    id: root

    required property var plugin
    property bool scanning: false

    accentColor: plugin.theme.surface0

    PluginIcon {
        anchors.centerIn: parent
        text: "󰑐"
        font.pixelSize: root.iconFontSize
        color: root.scanning ? root.plugin.theme.mauve : root.plugin.theme.text

        Behavior on color { ColorAnimation { duration: 200 } }

        RotationAnimator on rotation {
            running: root.scanning && root.visible
            from: 0
            to: 360
            duration: 1100
            loops: Animation.Infinite
            alwaysRunToEnd: true
        }
    }
}
