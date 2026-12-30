import QtQuick
import QtQuick.Layouts
import qs.sdk
import "Fields.js" as Fields

Page {
    id: root

    required property var target
    property string uuid: target.uuid || ""
    property bool loaded: false
    property bool working: false
    property bool raw: false
    property bool brief: target.fresh === true
    property bool temporary: false
    property string section: "connection"
    property string query: ""
    readonly property var profile: main.profile(uuid)
    readonly property bool connected: profile !== null && profile.state === 2

    back: true
    title: uuid !== "" ? (profile ? profile.name : "") : (target.hidden ? plugin.t("field_hidden", "Hidden network") : (target.fresh ? target.draft["connection.id"] : plugin.t("new", "New connection")))

    function shape() {
        if (!loaded) return;
        if (raw) form.groups = [{ "id": "raw", "title": "", "fields": Fields.every(form.draft, plugin.t, main.schema, section, query) }];
        else form.groups = brief ? Fields.brief(form.draft, plugin.t, target.hidden === true) : Fields.groups(form.draft, plugin.t, main.net, main.schema);
    }

    function save(activate) {
        if (working) return;
        if (Object.keys(form.errors).length > 0) return refuse(plugin.t("check_fields", "Check the red fields"));
        if (form.draft["connection.type"] === Fields.WIFI) {
            if (!form.draft[Fields.WIFI + ".ssid"]) return refuse(plugin.t("need_ssid", "Enter the network name"));
            if (!form.draft["connection.id"]) form.draft["connection.id"] = form.draft[Fields.WIFI + ".ssid"];
        }
        popup.note = "";
        working = true;
        const request = { "changes": form.changes(), "activate": activate, "temporary": temporary, "fresh": target.fresh === true && uuid === "" };
        if (uuid !== "") request.uuid = uuid;
        if (target.device) request.device = target.device;
        const here = life;
        const shown = popup;
        shown.ask("save", request, reply => {
            shown.report(reply);
            if (!here.on) return;
            working = false;
            if (!reply.error) return popup.leave(target);
            if (reply.error === "value") form.mark(reply.text, true);
            if (reply.uuid && !request.fresh) {
                uuid = reply.uuid;
                form.before = Object.assign({}, form.draft);
                form.gone = [];
            }
        });
    }

    function refuse(text) {
        popup.noteBad = true;
        popup.note = text;
    }

    Component.onCompleted: {
        if (uuid === "") {
            form.load({}, target.draft);
            loaded = true;
            shape();
            return;
        }
        temporary = profile !== null && profile.temporary;
        ask("get", { "uuid": uuid, "secrets": true }, reply => {
            if (!popup.report(reply)) return;
            const flat = Fields.flat(reply.settings);
            form.load(flat, flat);
            loaded = true;
            shape();
        });
    }
    onRawChanged: shape()
    onSectionChanged: shape()
    onQueryChanged: shape()

    actions: [
        PluginIconButton {
            visible: !root.brief
            icon: root.raw ? "󰉹" : "󰘦"
            accentColor: root.plugin.theme.surface0
            textColor: root.raw ? root.plugin.theme.mauve : root.plugin.theme.text
            onClicked: root.raw = !root.raw
        },
        PluginButton {
            visible: !root.working && !root.brief
            enabled: root.loaded
            text: root.plugin.t("save", "Save")
            accentColor: root.plugin.theme.surface0
            onClicked: root.save(false)
        },
        PluginButton {
            enabled: root.loaded && !root.working
            text: root.working ? root.plugin.t("connecting", "Connecting…") : (root.connected ? root.plugin.t("reconnect", "Save and reconnect") : root.plugin.t("connect", "Connect"))
            accentColor: root.working ? root.plugin.theme.surface0 : root.plugin.theme.mauve
            textColor: root.working ? root.plugin.theme.text : root.plugin.theme.base
            onClicked: root.save(true)
        }
    ]

    Notice {
        Layout.fillWidth: true
        plugin: root.plugin
        visible: !root.loaded
        busy: !root.loaded && root.popup.note === ""
    }

    RowLayout {
        Layout.fillWidth: true
        visible: root.raw
        layoutDirection: root.plugin.shell.layoutDirection
        spacing: root.popup.s(8)

        PluginDropdown {
            readonly property var sections: Object.keys(root.main.schema).sort()

            Layout.preferredWidth: root.popup.s(200)
            baseColor: root.plugin.theme.surface0
            options: sections
            currentIndex: sections.indexOf(root.section)
            onValueChanged: (index, value) => root.section = value
        }

        PluginInput {
            Layout.fillWidth: true
            baseColor: root.plugin.theme.surface0
            leadingIcon: "󰍉"
            showClearButton: true
            placeholderText: root.plugin.t("search_all", "Search all properties")
            onTextEdited: text => root.query = text
            onCleared: root.query = ""
        }
    }

    Form {
        id: form

        Layout.fillWidth: true
        visible: root.loaded
        popup: root.popup
        onShaped: root.shape()
        onSubmitted: root.save(true)
    }

    PluginButton {
        Layout.alignment: root.plugin.shell.rtl ? Qt.AlignRight : Qt.AlignLeft
        visible: root.loaded && !root.raw && !root.brief && form.draft["connection.type"] === "wireguard"
        icon: "󰐕"
        text: root.plugin.t("add_peer", "Add a peer")
        accentColor: root.plugin.theme.surface0
        onClicked: {
            form.touched = true;
            form.draft["wireguard.peers"] = (form.draft["wireguard.peers"] || []).concat([{ "public-key": "" }]);
            form.shaped();
        }
    }

    PluginButton {
        Layout.alignment: Qt.AlignHCenter
        visible: root.loaded && root.brief
        text: root.plugin.t("more", "More options")
        accentColor: root.plugin.theme.surface0
        onClicked: {
            root.brief = false;
            root.shape();
        }
    }

    ListRow {
        popup: root.popup
        pressable: false
        visible: root.loaded && !root.raw && !root.brief
        title: root.plugin.t("temporary", "Only until the next restart")
        text: root.plugin.t("temporary_text", "Saves nothing to the disk")

        PluginSwitch {
            checked: root.temporary
            onToggled: checked => root.temporary = checked
        }
    }
}
