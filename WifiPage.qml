import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.reusables
import qs.sdk
import "Fields.js" as Fields

Page {
    id: root

    property string chosen: ""
    property string adapter: plugin.setting("adapter", "")
    readonly property var adapters: main.adapters
    readonly property var device: adapters.find(entry => entry.name === adapter) || adapters.find(entry => entry.state === 100) || adapters[0] || null
    readonly property bool radio: main.net.wifi === true
    readonly property var networks: device && radio ? device.wifi.networks : []
    readonly property var current: networks.filter(network => network.active || linking(network))
    readonly property var known: order(networks.filter(network => network.saved.length > 0 && current.indexOf(network) < 0))
    readonly property var others: order(networks.filter(network => network.saved.length === 0 && current.indexOf(network) < 0))

    title: plugin.t("wifi", "Wi-Fi")

    function order(list) {
        const bars = network => Math.floor(network.strength / 25);
        return list.sort((a, b) => bars(b) - bars(a) || a.name.localeCompare(b.name));
    }

    function linking(network) {
        return main.busy[key(network)] === true || network.saved.some(uuid => main.busy[uuid] === true || (main.profile(uuid) || {}).state === 1 && main.profile(uuid).device === device.path);
    }

    function key(network) {
        return device.path + network.id;
    }

    function press(network) {
        if (network.active) return popup.open({ "kind": "profile", "uuid": device.uuid, "device": device.path, "network": network.id });
        if (network.saved.length > 0) return popup.connect(network.saved[0], { "device": device.path });
        if (network.security === "open" || network.security === "owe") return join(network, "");
        if (network.security.indexOf("eap") === 0) return popup.open({ "kind": "edit", "fresh": true, "device": device.path, "draft": draft(network, "") });
        chosen = chosen === network.id ? "" : network.id;
    }

    function draft(network, password) {
        const made = Fields.template(Fields.WIFI, network.name);
        made[Fields.WIFI + ".ssid"] = network.name;
        Object.assign(made, Fields.lock(network.security, {}));
        if (network.security === "wep") made[Fields.LOCK + ".wep-key0"] = password;
        else if (password !== "") made[Fields.LOCK + ".psk"] = password;
        for (const name in made) if (made[name] === null) delete made[name];
        return made;
    }

    function join(network, password) {
        const id = key(network);
        const where = device.path;
        popup.note = "";
        main.mark(id, true);
        chosen = "";
        const settle = popup.done(id);
        const here = life;
        main.call("save", { "changes": Fields.changes({}, draft(network, password), []), "activate": true, "fresh": true, "device": where }, reply => {
            settle(reply);
            if (here.on && network.security !== "open" && ["password", "refused"].indexOf(reply.error) >= 0) chosen = network.id;
        });
    }

    actions: [
        PluginDropdown {
            Layout.preferredWidth: root.popup.s(130)
            visible: root.adapters.length > 1
            baseColor: root.plugin.theme.surface0
            options: root.adapters.map(entry => entry.name + (entry.usb ? " · USB" : ""))
            currentIndex: root.device ? root.adapters.indexOf(root.device) : 0
            onValueChanged: index => {
                root.adapter = root.adapters[index].name;
                root.plugin.setSetting("adapter", root.adapter);
            }
        },
        PluginIconButton {
            visible: root.radio && root.device !== null
            icon: "󰐕"
            accentColor: root.plugin.theme.surface0
            onClicked: root.popup.open({ "kind": "edit", "fresh": true, "hidden": true, "device": root.device ? root.device.path : "", "draft": Object.assign(Fields.template(Fields.WIFI, ""), { "802-11-wireless.hidden": true }) })
        },
        ScanButton {
            plugin: root.plugin
            visible: root.radio && root.device !== null
            scanning: root.device !== null && root.device.wifi.scanning
            onClicked: root.main.send({ "do": "scan", "now": true })
        },
        LiveSwitch {
            main: root.main
            on: root.radio
            onToggled: checked => root.ask("radio", { "name": "wifi", "on": checked }, root.popup.report)
        }
    ]

    component Network: ListRow {
        id: row

        required property var modelData
        required property int index
        readonly property bool linking: root.linking(modelData)

        popup: root.popup
        icon: Fields.signal(modelData.strength)
        title: modelData.name
        on: modelData.active || linking
        busy: linking
        key: modelData.id
        places: root.places
        open: root.chosen === modelData.id
        text: {
            const kind = Fields.label(modelData.security, plugin.t);
            const bands = Array.from(new Set(modelData.points.map(point => Fields.band(point.frequency)))).sort().join(" + ");
            if (linking) return plugin.t("connecting", "Connecting…");
            if (modelData.active) return [plugin.t("connected", "Connected"), root.device.ip4 ? (root.device.ip4.addresses[0] || "").split("/")[0] : ""].filter(part => part !== "").join(" · ");
            return kind + " · \u200e" + bands;
        }
        onClicked: root.press(modelData)

        PluginButton {
            visible: row.linking || row.modelData.active
            text: row.linking ? row.plugin.t("cancel", "Cancel") : row.plugin.t("disconnect", "Disconnect")
            accentColor: row.level
            onClicked: {
                const uuid = row.modelData.active ? root.device.uuid : row.modelData.saved.find(id => root.main.busy[id] || (root.main.profile(id) || {}).state > 0);
                if (uuid) root.popup.disconnect(uuid);
            }
        }

        PluginIcon {
            visible: !row.on && row.modelData.security !== "open"
            text: "󰌾"
            font.pixelSize: root.popup.s(14)
            color: row.plugin.theme.subtext0
        }

        PluginButton {
            icon: "󰋽"
            iconFontSize: root.popup.s(16)
            horizontalPadding: 0
            Layout.preferredWidth: implicitHeight
            accentColor: row.level
            onClicked: root.popup.open({ "kind": "profile", "uuid": row.modelData.saved[0] || "", "device": root.device.path, "network": row.modelData.id })
        }

        below: Loader {
            Layout.fillWidth: true
            active: row.open
            sourceComponent: RowLayout {
                layoutDirection: row.plugin.shell.layoutDirection
                spacing: root.popup.s(8)

                PasswordInput {
                    id: password

                    Layout.fillWidth: true
                    Layout.preferredHeight: root.popup.s(36)
                    persistReveal: false
                    showSubmitButton: false
                    placeholderText: row.plugin.t("password", "Password")
                    baseColor: row.plugin.theme.surface1
                    lockBoxColor: row.plugin.theme.surface2
                    accentColor: row.plugin.theme.mauve
                    fontPixelSize: root.popup.s(13)
                    cornerRadius: row.plugin.theme.borderRadius
                    onAccepted: if (go.enabled) root.join(row.modelData, text)
                    Component.onCompleted: forceInputFocus()
                }

                PluginButton {
                    id: go

                    Layout.preferredHeight: root.popup.s(36)
                    enabled: password.text.length >= (row.modelData.security === "psk" ? 8 : 1)
                    opacity: enabled ? 1 : 0.5
                    text: row.plugin.t("connect", "Connect")
                    accentColor: row.plugin.theme.mauve
                    textColor: row.plugin.theme.base
                    onClicked: root.join(row.modelData, password.text)
                }
            }
        }
    }

    Loader {
        Layout.fillWidth: true
        active: root.networks.length === 0
        visible: active
        sourceComponent: Notice {
            plugin: root.plugin
            busy: root.radio && root.device !== null && root.device.wifi.scanning
            icon: root.device === null ? "󰤫" : "󰤮"
            title: root.device === null ? plugin.t("no_wifi", "No Wi-Fi adapter found") : (!root.radio ? plugin.t("wifi_off", "Wi-Fi is off") : (busy ? plugin.t("searching", "Looking for networks") : plugin.t("no_networks", "No networks found")))
            text: root.device !== null && !root.radio && root.main.net.wifiSwitch === false ? plugin.t("wifi_switch", "It is turned off by a switch or key on this computer") : ""
        }
    }

    Repeater {
        model: ScriptModel { objectProp: "id"; values: root.current }
        delegate: Network { order: index }
    }

    Caption {
        popup: root.popup
        visible: root.known.length > 0
        text: root.plugin.t("saved", "Saved")
    }

    Repeater {
        model: ScriptModel { objectProp: "id"; values: root.known }
        delegate: Network { order: root.current.length + index }
    }

    Caption {
        popup: root.popup
        visible: root.others.length > 0
        text: root.plugin.t("available", "Available")
    }

    Repeater {
        model: ScriptModel { objectProp: "id"; values: root.others }
        delegate: Network { order: root.current.length + root.known.length + index }
    }
}
