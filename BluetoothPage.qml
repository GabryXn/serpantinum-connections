import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import qs.sdk

Page {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool on: adapter !== null && adapter.enabled
    readonly property var devices: on ? adapter.devices.values : []
    readonly property var known: order(devices.filter(device => device.paired || device.connected))
    readonly property var others: order(devices.filter(device => !device.paired && !device.connected && device.deviceName !== ""))
    property string pairing: ""

    title: "Bluetooth"

    function order(list) {
        return list.sort((a, b) => b.connected - a.connected || a.name.localeCompare(b.name));
    }

    function scan(wanted) {
        if (on && adapter.discovering !== wanted) adapter.discovering = wanted;
    }

    function glyph(icon) {
        const icons = { "headset": "󰋎", "headphones": "󰋋", "audio": "󰓃", "keyboard": "󰌌", "mouse": "󰍽", "gaming": "󰊴", "phone": "󰄜", "computer": "󰌢", "camera": "󰄀", "printer": "󰐪", "watch": "󰢗", "display": "󰍹", "tablet": "󰓶" };
        const found = Object.keys(icons).find(name => String(icon).indexOf(name) >= 0);
        return found ? icons[found] : "󰂯";
    }

    onOnChanged: scan(true)
    Component.onCompleted: scan(true)
    Component.onDestruction: scan(false)

    actions: [
        ScanButton {
            plugin: root.plugin
            visible: root.on
            scanning: root.on && root.adapter.discovering
            onClicked: root.scan(!root.adapter.discovering)
        },
        LiveSwitch {
            visible: root.adapter !== null
            main: root.main
            on: root.on
            onToggled: checked => root.adapter.enabled = checked
        }
    ]

    component Device: ListRow {
        id: row

        required property var modelData
        required property int index
        busy: modelData.pairing || modelData.state === BluetoothDeviceState.Connecting || modelData.state === BluetoothDeviceState.Disconnecting
        readonly property bool paired: modelData.paired

        popup: root.popup
        icon: root.glyph(modelData.icon)
        title: modelData.name
        on: modelData.connected
        order: index
        key: modelData.address
        places: root.places
        text: {
            if (modelData.pairing) return plugin.t("pairing", "Pairing…");
            if (modelData.state === BluetoothDeviceState.Connecting) return plugin.t("connecting", "Connecting…");
            if (!modelData.connected) return paired ? "" : modelData.address;
            return [plugin.t("connected", "Connected"), modelData.batteryAvailable ? plugin.t("battery", "Battery {number}%").replace("{number}", Math.round(modelData.battery * 100)) : ""].filter(part => part !== "").join(" · ");
        }
        onClicked: {
            if (modelData.pairing) modelData.cancelPair();
            else if (busy) return;
            else if (modelData.connected) modelData.disconnect();
            else if (paired) modelData.connect();
            else {
                root.pairing = modelData.address;
                modelData.pair();
            }
        }
        onPairedChanged: {
            if (!paired || root.pairing !== modelData.address) return;
            root.pairing = "";
            modelData.trusted = true;
            if (!modelData.connected) modelData.connect();
        }

        PluginButton {
            text: row.modelData.pairing ? row.plugin.t("cancel", "Cancel") : (row.modelData.connected ? row.plugin.t("disconnect", "Disconnect") : (row.paired ? row.plugin.t("connect", "Connect") : row.plugin.t("pair", "Pair")))
            accentColor: row.level
            opacity: row.busy && !row.modelData.pairing ? 0.5 : 1
            onClicked: row.clicked()
        }

        PluginButton {
            visible: row.paired
            icon: "󰆴"
            iconFontSize: root.popup.s(15)
            horizontalPadding: 0
            Layout.preferredWidth: implicitHeight
            textColor: row.plugin.theme.red
            accentColor: row.level
            onClicked: row.modelData.forget()
        }
    }

    Notice {
        Layout.fillWidth: true
        plugin: root.plugin
        visible: root.known.length === 0 && root.others.length === 0
        busy: root.on && root.adapter.discovering
        icon: "󰂲"
        title: root.adapter === null ? plugin.t("no_bluetooth", "No Bluetooth adapter found") : (!root.on ? plugin.t("bluetooth_off", "Bluetooth is off") : (busy ? plugin.t("searching_devices", "Looking for devices") : plugin.t("no_devices", "No devices found")))
    }

    Repeater {
        model: ScriptModel { values: root.known }

        Device {}
    }

    Caption {
        popup: root.popup
        visible: root.others.length > 0
        text: root.plugin.t("available", "Available")
    }

    Repeater {
        model: ScriptModel { values: root.others }

        Device {}
    }
}
