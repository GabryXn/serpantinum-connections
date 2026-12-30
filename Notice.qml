import QtQuick
import QtQuick.Layouts
import qs.reusables
import qs.sdk

Item {
    id: root

    property var plugin: null
    property bool busy: false
    property string icon: ""
    property string title: ""
    property string text: ""

    implicitHeight: column.implicitHeight + plugin.s(48)

    onVisibleChanged: if (visible) pop.restart()
    onTitleChanged: if (visible) pop.restart()
    Component.onCompleted: if (visible) pop.restart()

    ParallelAnimation {
        id: pop

        NumberAnimation { target: column; property: "opacity"; from: 0; to: 1; duration: 200; easing.type: Easing.OutCubic }
        Spring { target: column; property: "scale"; from: 0.8; to: 1 }
    }

    ColumnLayout {
        id: column

        anchors.centerIn: parent
        width: parent.width - root.plugin.s(64)
        spacing: root.plugin.s(8)

        LoaderIcon {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: root.plugin.s(40)
            Layout.preferredHeight: root.plugin.s(40)
            visible: root.busy
            running: root.busy && root.visible
            accentColor: root.plugin.theme.mauve
        }

        PluginIcon {
            Layout.alignment: Qt.AlignHCenter
            visible: !root.busy && root.icon !== ""
            text: root.icon
            font.pixelSize: root.plugin.s(32)
            color: root.plugin.theme.subtext0
        }

        PluginText {
            Layout.fillWidth: true
            visible: text !== ""
            horizontalAlignment: Text.AlignHCenter
            text: root.title
            font.pixelSize: root.plugin.s(14)
            font.bold: true
            wrapMode: Text.Wrap
        }

        PluginText {
            Layout.fillWidth: true
            visible: text !== ""
            horizontalAlignment: Text.AlignHCenter
            text: root.text
            font.pixelSize: root.plugin.s(12)
            color: root.plugin.theme.subtext0
            wrapMode: Text.Wrap
        }
    }
}
