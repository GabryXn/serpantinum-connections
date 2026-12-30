import QtQuick
import QtQuick.Layouts
import qs.sdk
import "Fields.js" as Fields

Page {
    id: root

    required property var target
    readonly property var device: main.device(target.path)
    readonly property var found: device || ({})

    title: found.name || ""
    back: true
    onDeviceChanged: if (device === null) Qt.callLater(popup.leave, target)

    function act(action, on) {
        ask("device", { "device": target.path, "action": action, "on": on }, popup.report);
    }

    actions: [
        PluginButton {
            visible: root.found.virtual === true
            text: root.plugin.t("remove", "Remove")
            textColor: root.plugin.theme.red
            accentColor: root.plugin.theme.surface0
            onClicked: remove.asking = true
        },
        PluginButton {
            visible: root.found.state === 100
            text: root.plugin.t("reapply", "Apply again")
            accentColor: root.plugin.theme.surface0
            onClicked: root.act("reapply")
        },
        PluginButton {
            visible: root.found.managed === true
            text: root.found.state >= 40 ? root.plugin.t("disconnect", "Disconnect") : root.plugin.t("connect", "Connect")
            accentColor: root.found.state >= 40 ? root.plugin.theme.surface0 : root.plugin.theme.mauve
            textColor: root.found.state >= 40 ? root.plugin.theme.text : root.plugin.theme.base
            onClicked: root.act(root.found.state >= 40 ? "disconnect" : "connect")
        }
    ]

    Confirm {
        id: remove

        popup: root.popup
        question: root.plugin.t("remove_device", "Remove this device?")
        action: root.plugin.t("remove", "Remove")
        onAccepted: root.act("delete")
    }

    ListRow {
        popup: root.popup
        pressable: false
        title: root.plugin.t("managed", "Managed by NetworkManager")

        LiveSwitch {
            main: root.main
            on: root.found.managed === true
            onToggled: checked => root.act("managed", checked)
        }
    }

    ListRow {
        popup: root.popup
        pressable: false
        visible: root.found.managed === true
        title: root.plugin.t("field_auto", "Connect automatically")

        LiveSwitch {
            main: root.main
            on: root.found.auto === true
            onToggled: checked => root.act("auto", checked)
        }
    }

    Facts {
        popup: root.popup
        rows: [
            [root.plugin.t("status", "Status"), root.device ? root.popup.stateName(root.device) : ""],
            [root.plugin.t("connection", "Connection"), root.found.connection],
            [root.plugin.t("type", "Type"), root.device ? Fields.typeName(root.found.kind, root.plugin.t) : ""],
            [root.plugin.t("field_mac", "MAC address"), root.found.mac, true],
            [root.plugin.t("speed", "Speed"), root.found.speed > 0 ? root.found.speed + " Mbit/s" : ""],
            ["MTU", root.found.mtu || ""],
            [root.plugin.t("driver", "Driver"), root.found.driver]
        ]
    }

    Facts {
        popup: root.popup
        rows: root.popup.addressRows(root.found.ip4, root.found.ip6)
    }

    Caption {
        popup: root.popup
        visible: neighbours.count > 0
        text: root.plugin.t("neighbours", "Neighbours on the cable (LLDP)")
    }

    Repeater {
        id: neighbours

        model: root.found.neighbours || []

        ListRow {
            required property var modelData

            popup: root.popup
            pressable: false
            icon: "󰒍"
            title: modelData.name
            text: [modelData.port, modelData.text].filter(part => part !== "").join(" · ")
        }
    }
}
