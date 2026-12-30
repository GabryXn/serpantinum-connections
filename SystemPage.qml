import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.sdk
import "Fields.js" as Fields

Page {
    id: root

    readonly property var net: main.ready ? main.net : ({ "permissions": {}, "networking": false, "wwan": false, "checks": false, "checking": false })
    readonly property var states: ({ 1: plugin.t("net_none", "No connection"), 2: plugin.t("net_portal", "Sign-in needed"), 3: plugin.t("net_limited", "No internet"), 4: plugin.t("net_full", "Internet works") })

    title: plugin.t("system", "System")

    function may(name) {
        return net.permissions[name] !== "no";
    }

    ListRow {
        popup: root.popup
        pressable: false
        icon: "󰛳"
        title: root.plugin.t("networking", "Networking")
        text: root.plugin.t("networking_text", "Turns every connection on or off")

        LiveSwitch {
            enabled: root.may("enable-disable-network")
            main: root.main
            on: root.net.networking
            onToggled: checked => root.ask("networking", { "on": checked }, root.popup.report)
        }
    }

    ListRow {
        popup: root.popup
        pressable: false
        visible: root.main.devices.some(device => device.kind === "modem")
        icon: "󰢾"
        title: root.plugin.t("mobile", "Mobile broadband")

        LiveSwitch {
            enabled: root.may("enable-disable-wwan")
            main: root.main
            on: root.net.wwan
            onToggled: checked => root.ask("radio", { "name": "wwan", "on": checked }, root.popup.report)
        }
    }

    ListRow {
        popup: root.popup
        pressable: false
        icon: "󰖟"
        title: root.states[root.net.connectivity] || root.plugin.t("net_unknown", "Internet not checked")
        text: root.net.checks ? root.plugin.t("check_text", "Checks the internet access regularly") : ""

        PluginButton {
            text: root.net.connectivity === 2 ? root.plugin.t("open_portal", "Open sign-in") : root.plugin.t("check", "Check")
            onClicked: {
                if (root.net.connectivity === 2) root.plugin.openUrl("http://nmcheck.gnome.org/");
                else root.ask("check", {}, root.popup.report);
            }
        }

        LiveSwitch {
            visible: root.net.checks
            enabled: root.may("enable-disable-connectivity-check")
            main: root.main
            on: root.net.checking
            onToggled: checked => root.ask("checking", { "on": checked }, root.popup.report)
        }
    }

    ListRow {
        popup: root.popup
        pressable: false
        icon: "󰌢"
        title: root.plugin.t("hostname", "Computer name")

        PluginInput {
            id: hostname

            readonly property string saved: root.net.hostname || ""

            Layout.preferredWidth: root.popup.s(200)
            enabled: root.may("settings.modify.hostname")
            text: saved
            onSavedChanged: if (!hasFocus) text = saved
            onAccepted: text => root.ask("hostname", { "name": text.trim() }, reply => { if (!root.popup.report(reply)) hostname.text = hostname.saved; })
        }
    }

    Caption {
        popup: root.popup
        text: root.plugin.t("all_devices", "All network devices")
    }

    Repeater {
        model: ScriptModel { objectProp: "path"; values: root.main.devices.filter(device => device.real) }

        ListRow {
            required property var modelData
            required property int index

            popup: root.popup
            icon: Fields.icon(modelData.kind)
            title: modelData.name
            on: modelData.state === 100
            order: index + 4
            text: [Fields.typeName(modelData.kind, plugin.t), root.popup.stateName(modelData), modelData.connection !== modelData.name ? modelData.connection : ""].filter(part => part !== "").join(" · ")
            onClicked: root.popup.open({ "kind": "device", "path": modelData.path })
        }
    }
}
