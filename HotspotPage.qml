import QtQuick
import QtQuick.Layouts
import qs.sdk
import "Fields.js" as Fields

Page {
    id: root

    readonly property var profile: main.profiles.find(entry => entry.mode === "ap" && entry.state > 0) || main.profiles.find(entry => entry.mode === "ap") || null
    readonly property string uuid: profile ? profile.uuid : ""
    readonly property bool on: profile !== null && profile.state === 2
    readonly property bool working: main.busy["hotspot"] === true || profile !== null && profile.state === 1
    readonly property bool ready: main.ready
    readonly property string names: main.adapters.map(device => device.name).join("\n")
    property var shared: null

    title: plugin.t("hotspot", "Hotspot")

    function secret() {
        const letters = "abcdefghjkmnpqrstuvwxyz23456789";
        return Array.from({ "length": 12 }, () => letters[Math.floor(Math.random() * letters.length)]).join("");
    }

    function shape() {
        const all = Fields.wifi(form.draft, plugin.t).concat(Fields.locking(form.draft, plugin.t));
        const fields = [".ssid", ".band", ".channel"].map(key => all.find(field => field.key === Fields.WIFI + key)).filter(field => field);
        const names = main.adapters.map(device => device.name);
        const security = all.find(field => field.key === "@security");
        const kinds = ["psk", "sae", "open"];
        fields.push(Object.assign({}, security, { "options": kinds.map(kind => kind === "psk" ? "WPA2" : (kind === "sae" ? "WPA3" : plugin.t("open", "Open"))), "values": kinds }));
        if (Fields.security(form.draft) !== "open") fields.push(all.find(field => field.key === Fields.LOCK + ".psk"));
        if (names.length > 1) fields.push({ "key": "connection.interface-name", "type": "select", "label": plugin.t("device", "Device"), "options": [plugin.t("any", "Any")].concat(names), "values": [""].concat(names), "fallback": "" });
        form.groups = [{ "id": "hotspot", "title": "", "fields": fields }];
    }

    function read() {
        shared = null;
        if (profile === null) {
            const draft = Fields.template(Fields.WIFI, plugin.t("hotspot", "Hotspot"), { "connection.autoconnect": false, "ipv4.method": "shared", "ipv6.method": "ignore" });
            draft[Fields.WIFI + ".ssid"] = main.net.hostname || "Hotspot";
            draft[Fields.WIFI + ".mode"] = "ap";
            draft[Fields.WIFI + ".band"] = "bg";
            draft[Fields.LOCK + ".key-mgmt"] = "wpa-psk";
            draft[Fields.LOCK + ".psk"] = secret();
            form.load({}, draft);
            return;
        }
        ask("get", { "uuid": uuid, "secrets": true }, reply => {
            if (!popup.report(reply)) return;
            const flat = Fields.flat(reply.settings);
            form.load(flat, flat);
        });
        if (on) ask("share", { "uuid": uuid }, reply => { if (!reply.error) shared = reply; });
    }

    function start() {
        if (Object.keys(form.errors).length > 0) return popup.refuse(plugin.t("check_fields", "Check the red fields"));
        const password = form.draft[Fields.LOCK + ".psk"] || "";
        if (!form.draft[Fields.WIFI + ".ssid"]) return popup.refuse(plugin.t("need_ssid", "Enter the network name"));
        if (Fields.security(form.draft) !== "open" && password.length < 8) return popup.refuse(plugin.t("short_password", "The password needs at least 8 characters"));
        popup.note = "";
        main.mark("hotspot", true);
        const request = { "changes": form.changes(), "activate": true };
        if (uuid !== "") request.uuid = uuid;
        main.call("save", request, popup.done("hotspot"));
        return true;
    }

    onReadyChanged: if (ready) Qt.callLater(read)
    onNamesChanged: shape()
    onUuidChanged: read()
    onOnChanged: read()
    Component.onCompleted: read()

    actions: LiveSwitch {
        id: power

        visible: root.main.adapters.length > 0
        main: root.main
        on: root.on || root.working
        onToggled: checked => {
            if (checked) power.checked = root.start();
            else if (root.uuid !== "") root.popup.disconnect(root.uuid);
        }
    }

    Notice {
        Layout.fillWidth: true
        plugin: root.plugin
        visible: root.main.adapters.length === 0
        icon: "󰤫"
        title: plugin.t("no_wifi", "No Wi-Fi adapter found")
    }

    ShareCard {
        popup: root.popup
        shared: root.on ? root.shared : null
        name: root.shared ? root.shared.name : ""
    }

    Reveal {
        id: setup

        gap: root.popup.s(8)
        open: root.main.adapters.length > 0 && !root.on

        Form {
            id: form

            width: setup.width
            enabled: !root.working
            popup: root.popup
            onShaped: root.shape()
            onSubmitted: root.start()
        }
    }

    PluginText {
        Layout.fillWidth: true
        Layout.leftMargin: root.popup.s(4)
        Layout.rightMargin: root.popup.s(4)
        visible: setup.open
        horizontalAlignment: root.plugin.shell.textAlignment
        text: root.plugin.t("hotspot_text", "Shares this computer's internet over Wi-Fi. Most adapters leave their current network for it.")
        font.pixelSize: root.popup.s(12)
        color: root.plugin.theme.subtext0
        wrapMode: Text.Wrap
    }
}
