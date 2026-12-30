import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.sdk
import "Fields.js" as Fields

Page {
    id: root

    readonly property var profiles: main.profiles.filter(profile => profile.type === "vpn" || profile.type === "wireguard")

    title: "VPN"
    actions: [
        PluginButton {
            icon: "󰋺"
            text: root.plugin.t("import", "Import")
            accentColor: root.plugin.theme.surface0
            onClicked: root.popup.pick({ "title": root.plugin.t("import_title", "Import a VPN"), "button": root.plugin.t("import", "Import"), "filters": ["*.conf", "*.ovpn"] }, path => root.ask("import", { "path": path }, reply => {
                if (root.popup.report(reply)) root.popup.open({ "kind": "profile", "uuid": reply.uuid, "device": "", "network": "" });
            }))
        },
        PluginIconButton {
            icon: "󰐕"
            accentColor: root.plugin.theme.surface0
            onClicked: root.popup.open({ "kind": "edit", "draft": Fields.template("vpn", "VPN") })
        }
    ]

    Notice {
        Layout.fillWidth: true
        plugin: root.plugin
        visible: root.profiles.length === 0
        icon: "󰖂"
        title: plugin.t("no_vpn", "No VPN yet")
        text: plugin.t("no_vpn_text", "Import a WireGuard or OpenVPN file, or add one by hand")
    }

    Repeater {
        model: ScriptModel { objectProp: "uuid"; values: root.profiles }

        ProfileRow { popup: root.popup }
    }
}
