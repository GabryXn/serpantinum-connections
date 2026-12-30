import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.sdk
import "Fields.js" as Fields

ColumnLayout {
    id: root

    required property var popup
    readonly property var plugin: popup.plugin
    readonly property var main: popup.main
    property var before: ({})
    property var draft: ({})
    property var gone: []
    property var errors: ({})
    property var groups: []
    property bool touched: false
    property bool unsafe: false

    signal shaped()
    signal submitted()

    spacing: popup.s(8)

    onGroupsChanged: {
        for (const key in errors) if (!shows(key)) mark(key, false);
    }

    function shows(key) {
        return groups.some(group => group.fields.some(field => field.key === key));
    }

    function load(old, start) {
        before = old;
        draft = Object.assign({}, start);
        gone = [];
        errors = {};
        shaped();
        guard();
    }

    function guard() {
        unsafe = ["peap", "ttls", "tls"].indexOf(read("@eap")) >= 0 && !draft[Fields.AUTH + ".ca-cert"] && !draft[Fields.AUTH + ".system-ca-certs"];
    }

    function drop(section) {
        for (const key in draft) if (key.indexOf(section + ".") === 0) delete draft[key];
        if (gone.indexOf(section) < 0 && Object.keys(before).some(key => key.indexOf(section + ".") === 0)) gone = gone.concat([section]);
    }

    function read(key) {
        if (key === "@private") return (draft["connection.permissions"] || []).length > 0;
        if (key === "@security") return Fields.security(draft);
        if (key === "@eap") return (draft[Fields.AUTH + ".eap"] || [])[0];
        if (key === "@8021x") return (draft[Fields.AUTH + ".eap"] || []).length > 0;
        if (key === "@inner") return draft[Fields.AUTH + ".phase2-autheap"] ? "eap-" + draft[Fields.AUTH + ".phase2-autheap"] : draft[Fields.AUTH + ".phase2-auth"];
        if (key === "@controller") {
            const name = draft["connection.controller"] || draft["connection.master"] || "";
            const found = main.profiles.find(profile => profile.uuid === name || profile.interface !== "" && profile.interface === name);
            return found ? found.uuid : name;
        }
        return Fields.read(draft, key);
    }

    function write(key, value) {
        const auth = Fields.AUTH;
        if (key === "@private") draft["connection.permissions"] = value ? ["user:" + Quickshell.env("USER") + ":"] : null;
        else if (key === "@security") {
            const password = draft[Fields.LOCK + ".psk"];
            const changes = Fields.lock(value, draft);
            for (const name in changes) {
                if (name.indexOf(".") < 0) drop(name);
                else draft[name] = changes[name];
            }
            if (password && (value === "psk" || value === "sae")) draft[Fields.LOCK + ".psk"] = password;
        } else if (key === "@eap") {
            draft[auth + ".eap"] = [value];
            const inner = ["peap", "ttls", "fast"].indexOf(value) >= 0;
            if (!inner) draft[auth + ".phase2-autheap"] = null;
            if (!inner) draft[auth + ".phase2-auth"] = null;
            else if (!read("@inner")) draft[auth + ".phase2-auth"] = "mschapv2";
            if (value === "tls") draft[auth + ".password"] = null;
        } else if (key === "@8021x") {
            drop(auth);
            if (value) Object.assign(draft, { [auth + ".eap"]: ["peap"], [auth + ".phase2-auth"]: "mschapv2" });
        } else if (key === "@inner") {
            const own = value.indexOf("eap-") === 0;
            draft[auth + ".phase2-autheap"] = own ? value.slice(4) : null;
            draft[auth + ".phase2-auth"] = own ? null : value;
        } else if (key === "@controller") {
            const found = main.profile(value);
            for (const name of ["master", "slave-type"]) if (draft["connection." + name] !== undefined) draft["connection." + name] = null;
            draft["connection.controller"] = value;
            draft["connection.port-type"] = found ? found.type : null;
        } else if (key === "vpn.service-type") {
            draft[key] = value;
            draft["vpn.data"] = /openvpn$/.test(value) ? { "connection-type": "password" } : {};
            draft["vpn.secrets"] = null;
        } else if (key === Fields.WIFI + ".band") {
            draft[key] = value;
            draft[Fields.WIFI + ".channel"] = null;
        } else Fields.write(draft, key, value);

        const ip = key.match(/^(ipv[46])\.method$/);
        if (!ip) return;
        const closed = ["disabled", "ignore", "link-local"].indexOf(value) >= 0;
        if (closed) for (const name of ["address-data", "gateway", "route-data"]) draft[ip[1] + "." + name] = null;
        if (closed || value === "shared") for (const name of ["dns-data", "dns-search"]) draft[ip[1] + "." + name] = null;
    }

    function set(field, value) {
        touched = true;
        write(field.key, value);
        mark(field.key, false);
        shaped();
        guard();
    }

    function type(field, text) {
        try {
            write(field.key, Fields.fromText(field, text, read(field.key)));
            mark(field.key, false);
            guard();
        } catch (error) {
            mark(field.key, true);
        }
    }

    function mark(key, bad) {
        if ((errors[key] === true) === bad) return;
        const copy = Object.assign({}, errors);
        if (bad) copy[key] = true;
        else delete copy[key];
        errors = copy;
    }

    function changes() {
        return Fields.changes(before, draft, gone);
    }

    Repeater {
        model: ScriptModel { objectProp: "id"; values: root.groups }

        ColumnLayout {
            id: group

            required property var modelData
            required property int index

            Layout.fillWidth: true
            spacing: root.popup.s(6)
            opacity: motion.shown
            scale: motion.size
            transform: Translate { y: motion.shift }

            Motion {
                id: motion

                target: group
                order: group.index
                distance: root.popup.s(26)
            }

            RowLayout {
                Layout.fillWidth: true
                visible: group.modelData.title !== ""
                layoutDirection: root.plugin.shell.layoutDirection

                Caption {
                    popup: root.popup
                    text: group.modelData.title
                }

                PluginIconButton {
                    visible: group.modelData.peer !== undefined
                    size: root.popup.s(26)
                    iconFontSize: root.popup.s(13)
                    icon: "󰆴"
                    textColor: root.plugin.theme.red
                    onClicked: {
                        root.touched = true;
                        root.draft["wireguard.peers"] = root.draft["wireguard.peers"].filter((row, at) => at !== group.modelData.peer);
                        root.shaped();
                    }
                }
            }

            PluginCard {
                Layout.fillWidth: true
                implicitHeight: rows.implicitHeight + root.popup.s(16)
                clip: grow.running

                Behavior on implicitHeight {
                    enabled: root.touched

                    Spring { id: grow }
                }

                ColumnLayout {
                    id: rows

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.topMargin: root.popup.s(8)
                    anchors.leftMargin: root.popup.s(14)
                    anchors.rightMargin: root.popup.s(8)
                    spacing: root.popup.s(4)

                    Repeater {
                        model: ScriptModel { objectProp: "key"; values: group.modelData.fields }

                        FieldRow { form: root }
                    }

                    PluginText {
                        Layout.fillWidth: true
                        Layout.topMargin: root.popup.s(4)
                        Layout.bottomMargin: root.popup.s(4)
                        visible: group.modelData.id === "auth" && root.unsafe
                        horizontalAlignment: root.plugin.shell.textAlignment
                        text: root.plugin.t("no_ca", "Without a CA certificate, a fake network can steal your password")
                        font.pixelSize: root.popup.s(12)
                        color: root.plugin.theme.peach
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }
}
