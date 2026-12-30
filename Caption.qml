import QtQuick
import QtQuick.Layouts
import qs.sdk

PluginText {
    required property var popup

    Layout.fillWidth: true
    Layout.topMargin: popup.s(4)
    Layout.leftMargin: popup.s(4)
    Layout.rightMargin: popup.s(4)
    horizontalAlignment: popup.plugin.shell.textAlignment
    font.pixelSize: popup.s(12)
    font.weight: Font.DemiBold
    color: popup.plugin.theme.subtext0
    textFormat: Text.PlainText
    onVisibleChanged: if (visible) fade.restart()

    NumberAnimation on opacity { id: fade; from: 0; to: 1; duration: 350; easing.type: Easing.OutCubic }
}
