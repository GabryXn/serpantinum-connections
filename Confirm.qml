import QtQuick
import QtQuick.Layouts
import qs.sdk

Reveal {
    id: root

    required property var popup
    readonly property var plugin: popup.plugin
    property alias asking: root.open
    property string question: ""
    property string action: ""

    signal accepted()

    gap: popup.s(8)

    PluginCard {
        width: root.width
        height: root.popup.s(50)

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: root.popup.s(14)
            anchors.rightMargin: root.popup.s(10)
            layoutDirection: root.plugin.shell.layoutDirection
            spacing: root.popup.s(8)

            PluginText {
                Layout.fillWidth: true
                horizontalAlignment: root.plugin.shell.textAlignment
                text: root.question
                font.weight: Font.Medium
                elide: Text.ElideRight
            }

            PluginButton {
                text: root.action
                accentColor: root.plugin.theme.red
                textColor: root.plugin.theme.base
                onClicked: {
                    root.asking = false;
                    root.accepted();
                }
            }

            PluginButton {
                text: root.plugin.t("cancel", "Cancel")
                onClicked: root.asking = false
            }
        }
    }
}
