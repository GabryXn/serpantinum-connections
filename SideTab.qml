import QtQuick
import QtQuick.Layouts
import qs.sdk

Item {
    id: root

    required property var popup
    required property var modelData
    required property int index
    required property bool covered
    readonly property var plugin: popup.plugin
    readonly property bool on: popup.page === modelData.id
    readonly property color ink: covered ? plugin.theme.crust : (mouse.containsMouse ? plugin.theme.text : plugin.theme.subtext1)
    property real press: mouse.pressed ? 0.94 : 1

    height: popup.s(40)
    opacity: motion.shown
    scale: motion.size * press
    transform: Translate { x: (root.plugin.shell.rtl ? 1 : -1) * motion.shift }

    Behavior on press { Spring { fast: true } }

    onOnChanged: if (on) pop.restart()

    Motion {
        id: motion

        target: root
        order: root.index
        distance: root.popup.s(26)
    }

    Connections {
        target: root.popup

        function onVisibleChanged() { if (root.popup.visible) motion.play(); }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.plugin.theme.borderRadius
        color: root.plugin.theme.surface1
        opacity: mouse.containsMouse && !root.on ? 0.6 : 0

        Behavior on opacity { NumberAnimation { duration: 150 } }
    }

    Ripple {
        id: ripple

        ink: root.ink
        radius: root.plugin.theme.borderRadius
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.popup.s(12)
        anchors.rightMargin: root.popup.s(12)
        layoutDirection: root.plugin.shell.layoutDirection
        spacing: root.popup.s(10)

        PluginIcon {
            id: icon

            Layout.preferredWidth: root.popup.s(20)
            text: root.modelData.icon
            font.pixelSize: root.popup.s(17)
            color: root.ink

            Behavior on color { ColorAnimation { duration: 80 } }

            SequentialAnimation {
                id: pop

                PropertyAction { target: icon; property: "scale"; value: 0.6 }
                Spring { target: icon; property: "scale"; to: 1; fast: true; duration: 450 }
            }
        }

        PluginText {
            Layout.fillWidth: true
            horizontalAlignment: root.plugin.shell.textAlignment
            text: root.modelData.name
            textFormat: Text.PlainText
            font.weight: Font.Medium
            color: root.ink
            elide: Text.ElideRight

            Behavior on color { ColorAnimation { duration: 80 } }
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        scale: 1 / root.press
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: event => ripple.start(event.x, event.y)
        onClicked: root.popup.show(root.modelData.id)
    }
}
