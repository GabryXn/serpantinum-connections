import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property bool open: false
    property real gap: 0
    property real progress: open ? 1 : 0
    default property alias content: holder.data

    Layout.fillWidth: true
    Layout.topMargin: -gap * (1 - Math.min(1, progress))
    implicitHeight: holder.childrenRect.height * Math.max(0, progress)
    visible: open || progress > 0.001
    enabled: open
    opacity: Math.min(1, progress)
    clip: progress < 1

    Behavior on progress { Spring {} }

    Item {
        id: holder

        width: parent.width
        height: childrenRect.height
        scale: 0.92 + 0.08 * root.progress
        transformOrigin: Item.Top
    }
}
