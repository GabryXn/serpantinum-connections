import QtQuick
import QtQuick.Layouts
import qs.reusables
import qs.sdk

Item {
    id: root

    required property var popup
    readonly property var plugin: popup.plugin
    readonly property var asked: popup.prompt
    readonly property bool open: asked !== null
    property var prompt: null
    property var values: ({})
    property real progress: open ? 1 : 0
    property real shake: 0

    visible: open || progress > 0.001
    enabled: open

    Behavior on progress { Spring {} }

    onAskedChanged: {
        if (!asked) return;
        const found = {};
        for (const field of asked.fields) found[field.name] = field.value;
        values = found;
        prompt = asked;
        if (asked.again) shaking.restart();
    }

    SequentialAnimation {
        id: shaking

        PauseAnimation { duration: 180 }
        NumberAnimation { target: root; property: "shake"; from: 0; to: 1; duration: 60; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "shake"; to: 0; duration: 700; easing.type: Easing.OutElastic; easing.period: 0.25 }
    }

    function label(name) {
        if (/^(identity|username|user)$/i.test(name)) return plugin.t("username", "Username");
        if (/^(password|psk|wep-key\d|leap-password)$/i.test(name)) return plugin.t("password", "Password");
        if (/(private-key-password|cert-pass)$/.test(name)) return plugin.t("field_key_password", "Key password");
        if (/preshared-key$/.test(name)) return plugin.t("field_preshared", "Preshared key");
        if (name === "private-key") return plugin.t("field_key", "Private key");
        return name === "pin" ? "PIN" : name;
    }

    function answer(given) {
        popup.main.send({ "do": "answer", "prompt": prompt.id, "values": given });
    }

    Rectangle {
        anchors.fill: parent
        opacity: Math.min(1, root.progress)
        radius: root.plugin.theme.borderRadius
        color: Qt.alpha(root.plugin.theme.crust, 0.7)

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
            onWheel: wheel => wheel.accepted = true
        }
    }

    PluginCard {
        anchors.centerIn: parent
        width: root.popup.s(380)
        height: column.implicitHeight + root.popup.s(40)
        opacity: Math.min(1, root.progress)
        scale: 0.8 + 0.2 * root.progress
        transform: Translate {
            x: root.popup.s(14) * root.shake
            y: root.popup.s(40) * (1 - root.progress)
        }

        ColumnLayout {
            id: column

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: root.popup.s(20)
            spacing: root.popup.s(12)

            PluginText {
                Layout.fillWidth: true
                horizontalAlignment: root.plugin.shell.textAlignment
                text: root.prompt ? root.prompt.name : ""
                textFormat: Text.PlainText
                font.pixelSize: root.popup.s(16)
                font.bold: true
                elide: Text.ElideRight
            }

            PluginText {
                Layout.fillWidth: true
                visible: text !== ""
                horizontalAlignment: root.plugin.shell.textAlignment
                text: !root.prompt ? "" : (root.prompt.text || (root.prompt.again ? root.plugin.t("prompt_again", "That was not accepted. Try again.") : root.plugin.t("prompt_text", "Needed to connect")))
                textFormat: Text.PlainText
                font.pixelSize: root.popup.s(12)
                color: root.prompt && root.prompt.again && !root.prompt.text ? root.plugin.theme.red : root.plugin.theme.subtext0
                wrapMode: Text.Wrap
            }

            Repeater {
                id: inputs

                model: root.prompt ? root.prompt.fields : []

                ColumnLayout {
                    id: field

                    required property var modelData
                    required property int index

                    Layout.fillWidth: true
                    spacing: root.popup.s(4)

                    PluginText {
                        Layout.fillWidth: true
                        horizontalAlignment: root.plugin.shell.textAlignment
                        text: root.label(field.modelData.name)
                        textFormat: Text.PlainText
                        font.pixelSize: root.popup.s(12)
                        color: root.plugin.theme.subtext0
                    }

                    Loader {
                        Layout.fillWidth: true
                        Layout.preferredHeight: root.popup.s(36)
                        sourceComponent: field.modelData.secret ? hidden : open
                        onLoaded: if (field.modelData.secret && (field.index === 0 || !inputs.itemAt(0) || !root.prompt.fields[0].secret)) item.forceInputFocus()
                    }

                    Component {
                        id: hidden

                        PasswordInput {
                            persistReveal: false
                            showSubmitButton: false
                            baseColor: root.plugin.theme.surface1
                            lockBoxColor: root.plugin.theme.surface2
                            accentColor: root.plugin.theme.mauve
                            fontPixelSize: root.popup.s(13)
                            cornerRadius: root.plugin.theme.borderRadius
                            onTextEdited: text => root.values[field.modelData.name] = text
                            onAccepted: root.answer(root.values)
                        }
                    }

                    Component {
                        id: open

                        PluginInput {
                            text: field.modelData.value
                            onTextEdited: text => root.values[field.modelData.name] = text
                            onAccepted: root.answer(root.values)
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: root.popup.s(4)
                layoutDirection: root.plugin.shell.layoutDirection
                spacing: root.popup.s(8)

                PluginButton {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    text: root.plugin.t("cancel", "Cancel")
                    onClicked: root.answer(null)
                }

                PluginButton {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    text: root.plugin.t("connect", "Connect")
                    accentColor: root.plugin.theme.mauve
                    textColor: root.plugin.theme.base
                    onClicked: root.answer(root.values)
                }
            }
        }
    }
}
