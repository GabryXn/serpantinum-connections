import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.sdk

PluginCard {
    id: root

    required property var popup
    readonly property var plugin: popup.plugin
    property var rows: []
    property int order: 1
    readonly property var filled: rows.filter(row => row && row[1] !== undefined && row[1] !== null && String(row[1]) !== "")

    Layout.fillWidth: true
    visible: filled.length > 0
    implicitHeight: column.implicitHeight + popup.s(16)
    opacity: motion.shown
    scale: motion.size
    transform: Translate { y: motion.shift }

    Motion {
        id: motion

        target: root
        order: root.order
        distance: root.popup.s(26)
    }

    ColumnLayout {
        id: column

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0

        Repeater {
            model: root.filled.length

            RowLayout {
                id: fact

                required property int index
                readonly property var row: root.filled[index] || ["", ""]

                Layout.fillWidth: true
                Layout.leftMargin: root.popup.s(14)
                Layout.rightMargin: root.popup.s(8)
                Layout.minimumHeight: root.popup.s(28)
                layoutDirection: root.plugin.shell.layoutDirection
                spacing: root.popup.s(12)

                PluginText {
                    Layout.preferredWidth: root.popup.s(130)
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: root.popup.s(6)
                    horizontalAlignment: root.plugin.shell.textAlignment
                    text: fact.row[0]
                    font.pixelSize: root.popup.s(12)
                    color: root.plugin.theme.subtext0
                    elide: Text.ElideRight
                }

                PluginText {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: root.popup.s(6)
                    Layout.bottomMargin: root.popup.s(6)
                    horizontalAlignment: root.plugin.shell.textAlignment
                    text: String(fact.row[1])
                    textFormat: Text.PlainText
                    font.pixelSize: root.popup.s(12)
                    wrapMode: Text.Wrap
                    maximumLineCount: 6
                    elide: Text.ElideRight
                }

                PluginIconButton {
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: root.popup.s(2)
                    size: root.popup.s(24)
                    iconFontSize: root.popup.s(12)
                    opacity: fact.row[2] ? 1 : 0
                    enabled: fact.row[2] === true
                    icon: "󰆏"
                    accentColor: root.plugin.theme.surface1
                    onClicked: if (root.plugin.permissions.has("exec")) Quickshell.execDetached(["wl-copy", "--", String(fact.row[1]).replace(/\n/g, " ")])
                }
            }
        }
    }
}
