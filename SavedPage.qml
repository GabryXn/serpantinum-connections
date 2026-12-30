import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.sdk
import "Fields.js" as Fields

Page {
    id: root

    property string query: ""
    readonly property var profiles: main.profiles.filter(profile => profile.type !== "loopback" && (profile.name + " " + profile.interface + " " + Fields.typeName(profile.type, plugin.t)).toLowerCase().indexOf(query.toLowerCase().trim()) >= 0)

    title: plugin.t("saved", "Saved")
    actions: [
        PluginInput {
            Layout.preferredWidth: root.popup.s(200)
            baseColor: root.plugin.theme.surface0
            leadingIcon: "󰍉"
            showClearButton: true
            placeholderText: root.plugin.t("search", "Search")
            onTextEdited: text => root.query = text
            onCleared: root.query = ""
        },
        PluginIconButton {
            icon: "󰐕"
            accentColor: root.plugin.theme.surface0
            onClicked: root.popup.open({ "kind": "new" })
        }
    ]

    Notice {
        Layout.fillWidth: true
        plugin: root.plugin
        visible: root.profiles.length === 0
        icon: "󰆓"
        title: root.query !== "" ? plugin.t("nothing_found", "Nothing found") : plugin.t("no_saved", "Nothing saved yet")
    }

    Repeater {
        model: ScriptModel { objectProp: "uuid"; values: root.profiles }

        ProfileRow {
            popup: root.popup
            kinds: true
        }
    }
}
