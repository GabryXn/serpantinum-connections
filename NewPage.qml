import QtQuick
import QtQuick.Layouts
import qs.sdk
import "Fields.js" as Fields

Page {
    id: root

    title: plugin.t("new", "New connection")
    back: true

    function start(type) {
        popup.open({ "kind": "edit", "draft": Fields.template(type, Fields.typeName(type, plugin.t)) });
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: root.popup.s(8)
        rowSpacing: root.popup.s(8)
        layoutDirection: root.plugin.shell.layoutDirection

        Repeater {
            model: Fields.COMMON

            ListRow {
                required property string modelData
                required property int index

                Layout.preferredWidth: 1
                popup: root.popup
                order: index
                icon: Fields.icon(modelData)
                title: Fields.typeName(modelData, plugin.t)
                onClicked: root.start(modelData)
            }
        }
    }

    ListRow {
        popup: root.popup
        pressable: false
        icon: "󰇘"
        order: Fields.COMMON.length
        title: root.plugin.t("other_types", "Other types")

        PluginDropdown {
            Layout.preferredWidth: root.popup.s(200)
            options: Fields.OTHERS
            currentIndex: -1
            onValueChanged: (index, value) => root.start(value)
        }
    }
}
