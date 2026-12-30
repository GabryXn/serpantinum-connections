import QtQuick
import QtQuick.Layouts
import qs.sdk

Reveal {
    id: root

    required property var popup
    readonly property var plugin: popup.plugin
    property var shared: null
    property string name: ""
    property var kept: ({ "code": [], "password": "" })

    gap: popup.s(8)
    open: shared !== null
    onSharedChanged: if (shared) kept = shared

    PluginCard {
        width: root.width
        height: share.implicitHeight + root.popup.s(28)

        RowLayout {
            id: share

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: root.popup.s(14)
            layoutDirection: root.plugin.shell.layoutDirection
            spacing: root.popup.s(16)

            QrCode {
                Layout.preferredWidth: root.popup.s(150)
                Layout.preferredHeight: root.popup.s(150)
                radius: root.plugin.theme.borderRadius
                scale: 0.6 + 0.4 * root.progress
                code: root.kept.code
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: root.popup.s(6)

                PluginText {
                    Layout.fillWidth: true
                    visible: root.name !== ""
                    horizontalAlignment: root.plugin.shell.textAlignment
                    text: root.name
                    textFormat: Text.PlainText
                    font.pixelSize: root.popup.s(16)
                    font.bold: true
                    elide: Text.ElideRight
                }

                PluginText {
                    Layout.fillWidth: true
                    visible: root.kept.code.length > 0
                    horizontalAlignment: root.plugin.shell.textAlignment
                    text: root.plugin.t("scan_code", "Scan this code with a phone to connect")
                    font.pixelSize: root.popup.s(12)
                    color: root.plugin.theme.subtext0
                    wrapMode: Text.Wrap
                }

                TextEdit {
                    Layout.fillWidth: true
                    visible: text !== ""
                    readOnly: true
                    selectByMouse: true
                    textFormat: TextEdit.PlainText
                    horizontalAlignment: root.plugin.shell.textAlignment
                    text: root.kept.password
                    color: root.plugin.theme.text
                    selectionColor: root.plugin.theme.mauve
                    selectedTextColor: root.plugin.theme.base
                    font.family: root.plugin.theme.fontFamily
                    font.pixelSize: root.popup.s(16)
                    font.bold: true
                    wrapMode: TextEdit.WrapAnywhere
                }

                PluginText {
                    Layout.fillWidth: true
                    visible: root.kept.password === ""
                    horizontalAlignment: root.plugin.shell.textAlignment
                    text: root.plugin.t("no_password", "No saved password")
                    font.bold: true
                }
            }
        }
    }
}
