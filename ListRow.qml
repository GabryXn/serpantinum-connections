import QtQuick
import QtQuick.Layouts
import qs.reusables
import qs.sdk

Rectangle {
    id: root

    required property var popup
    readonly property var plugin: popup.plugin
    property string icon: ""
    property string title: ""
    property string text: ""
    property bool on: false
    property bool busy: false
    property bool pressable: true
    property bool open: false
    readonly property bool filled: on && !busy
    readonly property color tone: filled ? plugin.theme.mauve : plugin.theme.surface0
    readonly property color ink: filled ? plugin.theme.crust : plugin.theme.text
    readonly property color faint: filled ? Qt.alpha(plugin.theme.crust, 0.85) : plugin.theme.subtext0
    readonly property color level: filled ? plugin.theme.base : plugin.theme.surface1
    property alias order: motion.order
    property alias key: motion.key
    property alias places: motion.places
    property bool settled: false
    default property alias content: trail.data
    property alias below: below.data

    signal clicked()

    Layout.fillWidth: true
    implicitHeight: row.Layout.preferredHeight + (open ? below.implicitHeight + popup.s(14) : 0)
    radius: mouse.pressed ? plugin.theme.borderRadius * 2 : plugin.theme.borderRadius
    color: mouse.containsMouse && pressable ? Qt.tint(tone, filled ? Qt.alpha(plugin.theme.crust, 0.1) : Qt.alpha(plugin.theme.surface1, 0.45)) : tone
    opacity: motion.shown
    scale: motion.size * press
    z: on && motion.gliding ? 1 : 0
    clip: height < below.y + below.height
    transform: Translate { y: motion.shift }

    property real press: mouse.pressed ? 0.975 : 1

    Behavior on press { Spring { fast: true } }
    Behavior on radius { Spring { fast: true } }
    Behavior on color { ColorAnimation { duration: 150 } }
    Behavior on implicitHeight {
        enabled: root.settled

        Spring {}
    }

    onOnChanged: pop.restart()
    onOpenChanged: settled = true

    Motion {
        id: motion

        target: root
        distance: root.popup.s(26)
    }

    Ripple {
        id: ripple

        ink: root.ink
        radius: root.radius
    }

    MouseArea {
        id: mouse

        width: parent.width
        height: row.height
        enabled: root.pressable
        transform: Scale {
            origin.x: root.width / 2
            origin.y: root.height / 2
            xScale: 1 / root.press
            yScale: 1 / root.press
        }
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: event => ripple.start(event.x, event.y)
        onClicked: root.clicked()
    }

    ColumnLayout {
        id: column

        width: parent.width
        spacing: 0

        RowLayout {
            id: row

            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(root.popup.s(50), labels.implicitHeight + root.popup.s(10))
            Layout.leftMargin: root.popup.s(14)
            Layout.rightMargin: root.popup.s(10)
            layoutDirection: root.plugin.shell.layoutDirection
            spacing: root.popup.s(12)

            Item {
                id: badge

                Layout.preferredWidth: root.popup.s(22)
                Layout.preferredHeight: root.popup.s(22)
                visible: root.icon !== ""

                PluginIcon {
                    anchors.centerIn: parent
                    text: root.icon
                    font.pixelSize: root.popup.s(18)
                    color: root.ink
                    opacity: root.busy ? 0 : 1

                    Behavior on color { ColorAnimation { duration: 200 } }
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                }

                Loader {
                    anchors.fill: parent
                    active: root.busy
                    sourceComponent: LoaderIcon {
                        running: visible
                        accentColor: root.plugin.theme.mauve
                    }
                }

                SequentialAnimation {
                    id: pop

                    PropertyAction { target: badge; property: "scale"; value: 0.5 }
                    Spring { target: badge; property: "scale"; to: 1; fast: true }
                }
            }

            ColumnLayout {
                id: labels

                Layout.fillWidth: true
                spacing: root.popup.s(1)

                PluginText {
                    Layout.fillWidth: true
                    horizontalAlignment: root.plugin.shell.textAlignment
                    text: root.title
                    textFormat: Text.PlainText
                    font.weight: root.on ? Font.Bold : Font.Medium
                    color: root.ink
                    elide: Text.ElideRight
                }

                PluginText {
                    Layout.fillWidth: true
                    visible: text !== ""
                    horizontalAlignment: root.plugin.shell.textAlignment
                    text: root.text
                    textFormat: Text.PlainText
                    font.pixelSize: root.popup.s(11)
                    color: root.faint
                    elide: Text.ElideRight
                }
            }

            RowLayout {
                id: trail

                layoutDirection: root.plugin.shell.layoutDirection
                spacing: root.popup.s(6)
            }
        }

        ColumnLayout {
            id: below

            Layout.fillWidth: true
            Layout.leftMargin: root.popup.s(14)
            Layout.rightMargin: root.popup.s(14)
            visible: root.open || root.height > row.height + 1
            opacity: root.open ? 1 : 0
            spacing: root.popup.s(8)

            Behavior on opacity { NumberAnimation { duration: 180 } }
        }
    }
}
