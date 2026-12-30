import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.reusables
import qs.sdk

Item {
    id: root

    required property var popup
    readonly property var plugin: popup.plugin
    readonly property var main: popup.main
    property string title: ""
    property bool back: false
    property alias actions: actions.data
    property alias scroll: scroll
    default property alias body: column.data
    readonly property var life: ({ "on": true })
    readonly property var places: ({})

    Component.onDestruction: life.on = false

    function ask(what, options, done) {
        const here = life;
        main.call(what, options, reply => { if (here.on) done(reply); });
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: root.popup.s(8)

        RowLayout {
            id: head

            Layout.fillWidth: true
            Layout.preferredHeight: root.popup.s(36)
            layoutDirection: root.plugin.shell.layoutDirection
            spacing: root.popup.s(8)

            PluginIconButton {
                visible: root.back
                icon: root.plugin.shell.rtl ? "󰁔" : "󰁍"
                accentColor: root.plugin.theme.surface0
                onClicked: root.popup.back()
            }

            PluginText {
                Layout.fillWidth: true
                Layout.leftMargin: root.back ? 0 : root.popup.s(4)
                Layout.rightMargin: root.back ? 0 : root.popup.s(4)
                horizontalAlignment: root.plugin.shell.textAlignment
                text: root.title
                textFormat: Text.PlainText
                font.pixelSize: root.popup.s(17)
                font.bold: true
                elide: Text.ElideRight
            }

            RowLayout {
                id: actions

                layoutDirection: head.layoutDirection
                spacing: head.spacing
            }
        }

        Flickable {
            id: scroll

            readonly property bool long: contentHeight > height + 1

            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: column.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: StyledScrollBar {
                rootObj: root.popup
                visible: scroll.long
            }

            ColumnLayout {
                id: column

                width: scroll.width - (scroll.long ? root.popup.s(12) : 0)
                spacing: root.popup.s(8)
            }
        }
    }
}
