import QtQuick
import QtQuick.Layouts
import qs.reusables
import qs.sdk
import "Fields.js" as Fields

Page {
    id: root

    required property var target
    readonly property var profile: main.profile(target.uuid)
    readonly property var device: main.device(target.device || found.device)
    readonly property var network: device && device.wifi ? device.wifi.networks.find(entry => entry.id === target.network) || device.wifi.networks.find(entry => target.uuid !== "" && entry.saved.indexOf(target.uuid) >= 0) || null : null
    readonly property var found: profile || ({ "state": 0 })
    readonly property bool wifi: found.type === Fields.WIFI || network !== null
    readonly property bool linking: main.busy[target.uuid] === true || found.state === 1
    readonly property bool gone: profile === null && network === null
    property var shared: null

    title: profile ? profile.name : (network ? network.name : "")
    back: true
    property bool seen: false
    onGoneChanged: {
        if (!gone) seen = true;
        else if (seen) Qt.callLater(popup.leave, target);
    }

    function share() {
        if (shared) shared = null;
        else ask("share", { "uuid": target.uuid }, reply => { if (popup.report(reply)) shared = reply; });
    }

    actions: PluginButton {
        visible: root.profile !== null
        text: root.linking ? root.plugin.t("cancel", "Cancel") : (root.found.state === 2 ? root.plugin.t("disconnect", "Disconnect") : root.plugin.t("connect", "Connect"))
        accentColor: root.found.state > 0 || root.linking ? root.plugin.theme.surface0 : root.plugin.theme.mauve
        textColor: root.found.state > 0 || root.linking ? root.plugin.theme.text : root.plugin.theme.base
        onClicked: root.found.state > 0 || root.linking ? root.popup.disconnect(root.target.uuid) : root.popup.connect(root.target.uuid, root.wifi && root.device ? { "device": root.device.path } : {})
    }

    Flow {
        Layout.fillWidth: true
        visible: root.profile !== null
        layoutDirection: root.plugin.shell.layoutDirection
        spacing: root.popup.s(8)

        PluginButton {
            icon: "󰏫"
            text: root.plugin.t("edit", "Edit")
            accentColor: root.plugin.theme.surface0
            onClicked: root.popup.open({ "kind": "edit", "uuid": root.target.uuid })
        }

        PluginButton {
            visible: root.found.type === Fields.WIFI
            icon: "󰐲"
            text: root.plugin.t("share", "Share")
            accentColor: root.plugin.theme.surface0
            onClicked: root.share()
        }

        PluginButton {
            icon: "󰆏"
            text: root.plugin.t("duplicate", "Duplicate")
            accentColor: root.plugin.theme.surface0
            onClicked: root.ask("clone", { "uuid": root.target.uuid, "name": root.profile.name + " 2" }, reply => {
                if (root.popup.report(reply)) root.popup.open({ "kind": "edit", "uuid": reply.uuid });
            })
        }

        PluginButton {
            visible: root.found.type === "wireguard" || root.found.service === "openvpn"
            icon: "󰈇"
            text: root.plugin.t("export", "Export")
            accentColor: root.plugin.theme.surface0
            onClicked: root.popup.pick({ "title": root.plugin.t("export_title", "Export this VPN"), "button": root.plugin.t("export", "Export"), "save": root.profile.name.replace(/\//g, "-") + (root.found.type === "wireguard" ? ".conf" : ".ovpn") }, path => root.ask("export", { "uuid": root.target.uuid, "path": path }, reply => {
                if (!root.popup.report(reply)) return;
                root.popup.noteBad = false;
                root.popup.note = root.plugin.t("exported", "Saved to {path}. The file holds your keys.").replace("{path}", path);
            }))
        }

        PluginButton {
            icon: "󰆴"
            text: root.wifi ? root.plugin.t("forget", "Forget") : root.plugin.t("delete", "Delete")
            textColor: root.plugin.theme.red
            accentColor: root.plugin.theme.surface0
            onClicked: remove.asking = true
        }
    }

    Confirm {
        id: remove

        popup: root.popup
        question: root.wifi ? root.plugin.t("forget_ask", "Forget this network and its password?") : root.plugin.t("delete_ask", "Delete this connection?")
        action: root.wifi ? root.plugin.t("forget", "Forget") : root.plugin.t("delete", "Delete")
        onAccepted: root.ask("delete", { "uuid": root.target.uuid }, root.popup.report)
    }

    ShareCard {
        popup: root.popup
        shared: root.profile ? root.shared : null
    }

    Facts {
        popup: root.popup
        rows: [
            [root.plugin.t("status", "Status"), root.linking ? root.plugin.t("connecting", "Connecting…") : (root.found.state === 2 ? root.plugin.t("connected", "Connected") : root.plugin.t("disconnected", "Disconnected"))],
            [root.plugin.t("type", "Type"), root.network ? "" : (Fields.SERVICES[root.found.service] || root.found.service || Fields.typeName(root.found.type || "", root.plugin.t))],
            [root.plugin.t("signal", "Signal"), root.network ? root.network.strength + "%" : ""],
            [root.plugin.t("security", "Security"), root.network ? Fields.label(root.network.security, root.plugin.t) : ""],
            [root.plugin.t("speed", "Speed"), root.network && root.network.active && root.device.wifi.rate > 0 ? root.device.wifi.rate + " Mbit/s" : ""],
            [root.plugin.t("device", "Device"), root.found.state === 2 && root.device ? root.device.name : root.found.interface],
            [root.plugin.t("last_used", "Last used"), root.found.used > 0 && root.found.state === 0 ? Qt.formatDateTime(new Date(root.found.used * 1000), root.plugin.shell.is12Hour ? "d MMM yyyy, h:mm AP" : "d MMM yyyy, hh:mm") : ""]
        ]
    }

    Facts {
        popup: root.popup
        rows: root.found.state === 2 ? root.popup.addressRows(root.found.ip4, root.found.ip6) : []
    }

    Caption {
        popup: root.popup
        visible: root.network !== null
        text: root.plugin.t("points", "Access points")
    }

    Repeater {
        model: root.network ? root.network.points.length : 0

        ListRow {
            id: point

            required property int index
            readonly property var row: root.network && root.network.points[index] || ({ "strength": 0, "frequency": 0, "bssid": "" })

            popup: root.popup
            order: index + 3
            pressable: false
            icon: Fields.signal(row.strength)
            on: row.active === true
            title: row.bssid
            text: [Fields.band(row.frequency), root.plugin.t("channel", "Channel {number}").replace("{number}", Fields.channel(row.frequency)), row.width > 0 ? row.width + " MHz" : "", row.strength + "%"].filter(part => part !== "").join(" · ")

            PluginButton {
                visible: root.profile !== null && !point.on && root.network.points.length > 1
                text: root.plugin.t("connect", "Connect")
                onClicked: root.popup.connect(root.target.uuid, { "device": root.device.path, "point": point.row.path })
            }
        }
    }
}
