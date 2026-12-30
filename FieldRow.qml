import QtQuick
import QtQuick.Layouts
import qs.reusables
import qs.sdk
import "Fields.js" as Fields

GridLayout {
    id: root

    required property var modelData
    required property var form
    readonly property var field: modelData
    readonly property var popup: form.popup
    readonly property var plugin: popup.plugin
    readonly property bool tall: ["pairs", "secrets", "json"].indexOf(field.type) >= 0
    readonly property bool bad: form.errors[field.key] === true

    Layout.fillWidth: true
    columns: tall ? 1 : 2
    columnSpacing: popup.s(12)
    rowSpacing: popup.s(4)
    layoutDirection: plugin.shell.layoutDirection
    transform: Translate { id: slide }
    Component.onCompleted: if (form.touched) enter.start()

    ParallelAnimation {
        id: enter

        NumberAnimation { target: root; property: "opacity"; from: 0; to: 1; duration: 250; easing.type: Easing.OutCubic }
        Spring { target: slide; property: "y"; from: -root.popup.s(14); to: 0 }
    }

    PluginText {
        Layout.fillWidth: true
        Layout.topMargin: root.tall ? root.popup.s(6) : 0
        horizontalAlignment: root.plugin.shell.textAlignment
        text: root.field.label
        textFormat: Text.PlainText
        font.pixelSize: root.popup.s(12)
        color: root.bad ? root.plugin.theme.red : root.plugin.theme.text
        elide: Text.ElideRight
    }

    Loader {
        Layout.fillWidth: root.tall
        Layout.preferredWidth: root.field.type === "switch" ? implicitWidth : root.popup.s(270)
        Layout.preferredHeight: root.tall ? root.popup.s(84) : root.popup.s(34)
        Layout.bottomMargin: root.tall ? root.popup.s(6) : 0
        sourceComponent: ({ "switch": toggle, "select": select, "choice": select, "secret": secret, "file": file })[root.field.type] || input
    }

    Component {
        id: toggle

        PluginSwitch {
            function load() {
                const value = root.form.read(root.field.key);
                checked = value === undefined || value === null ? root.field.fallback === true : value === true;
            }

            onToggled: checked => root.form.set(root.field, checked)
            Component.onCompleted: load()

            Connections {
                target: root.form

                function onShaped() { load(); }
            }
        }
    }

    Component {
        id: select

        PluginDropdown {
            id: list

            property var given

            readonly property bool strange: given !== undefined && given !== null && given !== "" && root.field.values.indexOf(given) < 0
            readonly property var all: strange ? root.field.values.concat([given]) : root.field.values

            function load() {
                const value = root.form.read(root.field.key);
                given = value === undefined || value === null || value === "" ? root.field.fallback : value;
                currentIndex = all.indexOf(given);
            }

            options: strange ? root.field.options.concat([String(given)]) : root.field.options
            allowCustomValue: root.field.type === "choice"
            onValueChanged: index => root.form.set(root.field, all[index])
            onCustomAccepted: text => root.form.set(root.field, text.trim())
            Component.onCompleted: load()

            Connections {
                target: root.form

                function onShaped() { list.load(); }
            }
        }
    }

    Component {
        id: secret

        PasswordInput {
            id: hidden

            function load() {
                const value = root.form.read(root.field.key);
                if (!hasFocus) text = value === undefined || value === null ? "" : String(value);
            }

            persistReveal: false
            showSubmitButton: false
            baseColor: root.plugin.theme.surface1
            lockBoxColor: root.plugin.theme.surface2
            accentColor: root.plugin.theme.mauve
            fontPixelSize: root.popup.s(12)
            cornerRadius: root.plugin.theme.borderRadius
            onTextEdited: text => root.form.type(root.field, text)
            onAccepted: root.form.submitted()
            Component.onCompleted: load()

            Connections {
                target: root.form

                function onShaped() { hidden.load(); }
            }
        }
    }

    Component {
        id: file

        RowLayout {
            layoutDirection: root.plugin.shell.layoutDirection
            spacing: root.popup.s(6)

            PluginInput {
                id: path

                function load() {
                    if (!hasFocus) text = root.form.read(root.field.key) || "";
                }

                Layout.fillWidth: true
                Layout.fillHeight: true
                hasError: root.bad
                placeholderText: root.plugin.t("none", "None")
                onTextEdited: text => root.form.type(Object.assign({}, root.field, { "type": "text" }), text)
                Component.onCompleted: load()

                Connections {
                    target: root.form

                    function onShaped() { path.load(); }
                }
            }

            PluginIconButton {
                size: root.popup.s(34)
                iconFontSize: root.popup.s(15)
                icon: "󰝰"
                accentColor: root.plugin.theme.surface1
                onClicked: root.popup.pick({ "title": root.field.label, "button": root.plugin.t("choose", "Choose") }, path => root.form.set(root.field, path))
            }
        }
    }

    Component {
        id: input

        PluginInput {
            id: line

            function load() {
                if (!hasFocus) text = Fields.toText(root.field, root.form.read(root.field.key));
            }

            multiLine: root.tall
            hasError: root.bad
            placeholderText: root.field.hint || ""
            onTextEdited: text => root.form.type(root.field, text)
            onAccepted: if (!multiLine) root.form.submitted()
            Component.onCompleted: load()

            Connections {
                target: root.form

                function onShaped() { line.load(); }
            }
        }
    }
}
