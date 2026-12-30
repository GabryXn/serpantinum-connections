import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.sdk
import "Fields.js" as Fields

Page {
    id: root

    readonly property var profiles: main.profiles.filter(profile => profile.type === Fields.WIRED || profile.type === "pppoe")

    title: plugin.t("ethernet", "Ethernet")
    actions: PluginIconButton {
        icon: "󰐕"
        accentColor: root.plugin.theme.surface0
        onClicked: root.popup.open({ "kind": "edit", "draft": Fields.template(Fields.WIRED, root.plugin.t("ethernet", "Ethernet")) })
    }

    Notice {
        Layout.fillWidth: true
        plugin: root.plugin
        visible: root.main.cards.length === 0
        icon: "󰈂"
        title: plugin.t("no_ethernet", "No network card found")
    }

    Repeater {
        model: ScriptModel { objectProp: "path"; values: root.main.cards }

        ListRow {
            id: card

            required property var modelData
            required property int index
            readonly property bool linking: modelData.state >= 40 && modelData.state < 100

            popup: root.popup
            icon: modelData.carrier ? "󰈀" : "󰈂"
            title: modelData.name
            on: modelData.state === 100 || linking
            busy: linking
            order: index
            text: !modelData.carrier ? plugin.t("unplugged", "No cable") : (linking ? plugin.t("connecting", "Connecting…") : (modelData.state === 100 ? [plugin.t("connected", "Connected"), modelData.ip4 ? (modelData.ip4.addresses[0] || "").split("/")[0] : "", root.speed(modelData.speed)].filter(part => part !== "").join(" · ") : plugin.t("disconnected", "Disconnected")))
            onClicked: root.popup.open({ "kind": "device", "path": modelData.path })

            LiveSwitch {
                visible: card.modelData.carrier
                main: root.main
                on: card.on
                filled: card.filled
                onToggled: checked => root.ask("device", { "device": card.modelData.path, "action": checked ? "connect" : "disconnect" }, root.popup.report)
            }
        }
    }

    Caption {
        popup: root.popup
        visible: root.profiles.length > 0
        text: root.plugin.t("saved", "Saved")
    }

    Repeater {
        model: ScriptModel { objectProp: "uuid"; values: root.profiles }

        ProfileRow { popup: root.popup }
    }

    function speed(value) {
        if (value <= 0) return "";
        return value >= 1000 ? (value / 1000) + " Gbit/s" : value + " Mbit/s";
    }
}
