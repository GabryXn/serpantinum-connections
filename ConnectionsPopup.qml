import QtQuick
import QtQuick.Layouts
import qs
import qs.plugins
import qs.reusables
import qs.sdk
import "Fields.js" as Fields

HostedPanel {
    id: root

    required property var main
    readonly property var plugin: main.plugin
    property string page: plugin.setting("page", "wifi")
    property var view: null
    property var past: []
    property int count: 0
    property string note: ""
    property bool noteBad: true
    readonly property var prompt: main.prompts.length > 0 ? main.prompts[0] : null
    readonly property bool extra: page.indexOf(":") >= 0
    readonly property var extras: PluginManager.additionsFor("network.tab")
    readonly property var pages: [
        { "id": "wifi", "icon": "󰤨", "name": plugin.t("wifi", "Wi-Fi"), "file": "WifiPage.qml" },
        { "id": "ethernet", "icon": "󰈀", "name": plugin.t("ethernet", "Ethernet"), "file": "EthernetPage.qml" },
        { "id": "bluetooth", "icon": "󰂯", "name": "Bluetooth", "file": "BluetoothPage.qml" },
        { "id": "vpn", "icon": "󰖂", "name": "VPN", "file": "VpnPage.qml" },
        { "id": "hotspot", "icon": "󰀂", "name": plugin.t("hotspot", "Hotspot"), "file": "HotspotPage.qml" },
        { "id": "saved", "icon": "󰆓", "name": plugin.t("saved", "Saved"), "file": "SavedPage.qml" },
        { "id": "system", "icon": "󰒓", "name": plugin.t("system", "System"), "file": "SystemPage.qml" }
    ]

    readonly property var life: ({ "on": true })
    readonly property var tabs: pages.concat(extras.map(tab => ({ "id": tab.key, "icon": tab.icon, "name": tab.name })))
    readonly property Item focused: Window.activeFocusItem
    readonly property bool typing: focused !== null && focused.cursorPosition !== undefined && page !== "saved" && page !== "system"
    readonly property bool editing: typing || prompt !== null || view !== null && view.kind === "edit"
    readonly property bool ready: main.ready || extra || page === "bluetooth"

    property real introMain: 0
    property real introContent: 0

    handlesEscape: false

    function gotoTab(name) {
        const wanted = ({ "wlan": "wifi", "bt": "bluetooth", "eth": "ethernet", "wired": "ethernet" })[name] || name;
        if (pages.some(entry => entry.id === wanted)) show(wanted);
    }

    function show(id) {
        note = "";
        const old = page;
        page = id;
        plugin.setSetting("page", id.indexOf(":") >= 0 ? "wifi" : id);
        if (visible && old !== id) turn(place(id) > place(old) ? 1 : -1);
        if (view === null) return;
        view = null;
        past = [];
        views.show("", {}, -1);
    }

    function place(id) {
        return tabs.findIndex(tab => tab.id === id);
    }

    function step(way) {
        if (!editing) show(tabs[(place(page) + way + tabs.length) % tabs.length].id);
    }

    function turn(way) {
        const found = pages.find(entry => entry.id === page);
        stage.show(found ? found.file : "", { "popup": root }, way);
    }

    function present(way) {
        const file = view ? ({ "edit": "Editor.qml", "device": "DeviceView.qml", "new": "NewPage.qml", "profile": "Details.qml" })[view.kind] : "";
        views.show(file, view && view.kind !== "new" ? { "popup": root, "target": view } : { "popup": root }, way);
    }

    function open(next) {
        note = "";
        if (view) past = past.concat([view]);
        next.id = ++count;
        view = next;
        present(1);
    }

    function back() {
        note = "";
        view = past.length > 0 ? past[past.length - 1] : null;
        past = past.slice(0, -1);
        present(-1);
    }

    function leave(target) {
        if (!view || view.id !== target.id) return;
        if (past.length > 0 && past[past.length - 1].kind === "new") past = past.slice(0, -1);
        back();
    }

    function ask(what, options, done) {
        const here = life;
        main.call(what, options, reply => { if (here.on) done(reply); });
    }

    function report(reply) {
        const text = main.problem(reply);
        noteBad = true;
        note = text;
        return text === "";
    }

    function refuse(text) {
        noteBad = true;
        note = text;
        return false;
    }

    function connect(uuid, options) {
        note = "";
        main.mark(uuid, true);
        main.call("connect", Object.assign({ "uuid": uuid }, options || {}), done(uuid));
    }

    function done(key) {
        const here = life;
        const owner = main;
        return reply => {
            owner.mark(key, false);
            if (here.on) report(reply);
        };
    }

    function disconnect(uuid) {
        note = "";
        ask("disconnect", { "uuid": uuid }, report);
    }

    function stateName(device) {
        if (!device.managed) return plugin.t("unmanaged", "Not managed");
        if (device.state >= 40 && device.state < 100) return plugin.t("connecting", "Connecting…");
        if (device.state === 100) return plugin.t("connected", "Connected");
        return device.state < 30 ? plugin.t("unavailable", "Unavailable") : plugin.t("disconnected", "Disconnected");
    }

    function addressRows(four, six) {
        const both = name => (four ? four[name] : []).concat(six ? six[name] : []);
        return [
            ["IPv4", four ? four.addresses.join("\n") : "", true],
            ["IPv6", six ? six.addresses.join("\n") : "", true],
            [plugin.t("gateway", "Gateway"), [four, six].map(ip => ip ? ip.gateway : "").filter(text => text !== "").join("\n"), true],
            ["DNS", Array.from(new Set(both("dns"))).join("\n"), true],
            [plugin.t("field_search", "Search domains"), Array.from(new Set(both("domains"))).join(", ")],
            [plugin.t("routes", "Routes"), both("routes").join("\n")]
        ];
    }

    function handleEscape() {
        if (picker.active) picker.active = false;
        else if (prompt) main.send({ "do": "answer", "prompt": prompt.id, "values": null });
        else if (view) back();
        else if (note !== "") note = "";
        else return false;
        return true;
    }

    function pick(options, done) {
        picker.options = options;
        picker.done = done;
        picker.active = true;
    }

    function startExit(done) {
        exitCallback = done;
        introAnim.stop();
        exitAnim.restart();
    }

    Shortcut {
        sequence: "Tab"
        enabled: root.visible && !picker.active
        onActivated: root.step(1)
    }

    Shortcut {
        sequence: "Backtab"
        enabled: root.visible && !picker.active
        onActivated: root.step(-1)
    }

    onVisibleChanged: {
        introAnim.stop();
        exitAnim.stop();
        introMain = 0;
        introContent = 0;
        if (visible) {
            introAnim.restart();
            turn(1);
            scheduleFocus();
        } else {
            stopFocusTimer();
            picker.active = false;
            view = null;
            past = [];
            note = "";
            stage.reset();
            views.reset();
        }
    }

    Binding {
        target: root.main
        property: "shown"
        value: root.visible
    }

    Binding {
        target: root.main
        property: "scanning"
        value: root.visible && root.page === "wifi"
    }

    Component.onDestruction: {
        rows.model = 0;
        life.on = false;
        main.shown = false;
        main.scanning = false;
    }

    ParallelAnimation {
        id: introAnim

        NumberAnimation { target: root; property: "introMain"; to: 1; duration: 800; easing.type: Easing.OutExpo }
        SequentialAnimation {
            PauseAnimation { duration: 100 }
            NumberAnimation { target: root; property: "introContent"; to: 1; duration: 700; easing.type: Easing.OutExpo }
        }
    }

    SequentialAnimation {
        id: exitAnim

        ParallelAnimation {
            NumberAnimation { target: root; property: "introContent"; to: 0; duration: 150; easing.type: Easing.InCubic }
            SequentialAnimation {
                PauseAnimation { duration: 50 }
                NumberAnimation { target: root; property: "introMain"; to: 0; duration: 150; easing.type: Easing.InQuart }
            }
        }
        ScriptAction { script: root.finishExit() }
    }

    PluginCard {
        anchors.fill: parent
        baseColor: root.plugin.theme.base
        opacity: root.introMain
        scale: 0.95 + 0.05 * root.introMain
        transform: Translate { y: root.s(20) * (1 - root.introMain) }

        RowLayout {
            anchors.fill: parent
            anchors.margins: root.s(12)
            layoutDirection: root.plugin.shell.layoutDirection
            spacing: root.s(12)

            PluginCard {
                Layout.preferredWidth: root.s(166)
                Layout.fillHeight: true

                Rectangle {
                    id: pill

                    readonly property real spot: Math.max(0, root.place(root.page)) * root.s(44)
                    property real head: spot
                    property real tail: spot

                    x: root.s(8)
                    y: root.s(8) + Math.min(head, tail)
                    width: parent.width - root.s(16)
                    height: Math.abs(head - tail) + root.s(40)
                    radius: root.plugin.theme.borderRadius
                    color: root.plugin.theme.mauve

                    Behavior on head { Spring { fast: true; duration: 300 } }
                    Behavior on tail { Spring { duration: 560 } }
                }

                Column {
                    x: root.s(8)
                    y: root.s(8)
                    width: parent.width - root.s(16)
                    spacing: root.s(4)

                    Repeater {
                        id: rows

                        model: root.tabs

                        SideTab {
                            popup: root
                            width: parent.width
                            covered: Math.abs(pill.y + pill.height / 2 - root.s(8) - y - height / 2) < pill.height / 2
                        }
                    }
                }
            }

            ColumnLayout {
                spacing: root.s(8)
                opacity: root.introContent
                transform: Translate { y: root.s(15) * (1 - root.introContent) }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    Stage {
                        id: stage

                        property real aside: root.view === null ? 0 : 1

                        anchors.fill: parent
                        distance: root.s(40)
                        visible: root.ready && aside < 1
                        enabled: root.view === null
                        opacity: 1 - aside
                        layer.enabled: aside > 0 && aside < 1
                        transform: Translate { x: -root.s(40) * stage.aside }

                        Behavior on aside { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    }

                    Stage {
                        id: views

                        anchors.fill: parent
                        distance: root.s(60)
                        sideways: true
                        late: true
                        visible: root.ready
                    }

                    PluginTabs {
                        anchors.fill: parent
                        place: "network.tab"
                        current: root.extra ? root.page : ""
                        shown: root.visible && root.extra
                    }

                    Notice {
                        id: blocked

                        anchors.fill: parent
                        plugin: root.plugin
                        visible: !root.ready
                        busy: root.main.allowed && !root.main.missing && !root.main.arrived
                        icon: root.main.allowed ? "󰤫" : "󰌾"
                        title: !root.main.allowed ? plugin.t("blocked", "Permission needed") : (root.main.missing ? plugin.t("no_python", "Python is missing") : (busy ? "" : plugin.t("stopped", "NetworkManager is not running")))
                        text: !root.main.allowed ? plugin.t("blocked_text", "Allow this plugin to see the network and run programs in its settings") : (root.main.missing ? plugin.t("no_python_text", "Install python3 to use this popup") : (busy ? "" : plugin.t("stopped_text", "Start its service, and the list appears here")))
                    }
                }

                Reveal {
                    id: bar

                    property string kept: ""
                    readonly property string text: root.note

                    gap: root.s(8)
                    open: text !== ""
                    onTextChanged: if (text !== "") kept = text

                    PluginCard {
                        width: bar.width
                        height: message.implicitHeight + root.s(16)

                        RowLayout {
                            id: message

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: root.s(14)
                            anchors.rightMargin: root.s(8)
                            layoutDirection: root.plugin.shell.layoutDirection
                            spacing: root.s(8)

                            PluginText {
                                Layout.fillWidth: true
                                horizontalAlignment: root.plugin.shell.textAlignment
                                text: bar.kept
                                textFormat: Text.PlainText
                                color: root.noteBad ? root.plugin.theme.red : root.plugin.theme.text
                                font.pixelSize: root.s(12)
                                wrapMode: Text.Wrap
                                maximumLineCount: 4
                                elide: Text.ElideRight
                            }

                            PluginIconButton {
                                icon: "󰅖"
                                size: root.s(28)
                                iconFontSize: root.s(14)
                                accentColor: root.plugin.theme.surface1
                                onClicked: root.note = ""
                            }
                        }
                    }
                }
            }
        }

        Prompt {
            anchors.fill: parent
            popup: root
        }
    }

    Loader {
        id: picker

        property var options: ({})
        property var done: null

        active: false
        sourceComponent: FilePicker {
            rootObj: root
            titleText: picker.options.title
            doneButtonText: picker.options.button
            nameFilters: picker.options.filters || ["*"]
            saveMode: picker.options.save !== undefined
            onFileSelected: path => picker.done(String(path).startsWith("file://") ? decodeURIComponent(String(path).slice(7)) : String(path))
            onClosed: Qt.callLater(() => picker.active = false)
        }
        onLoaded: options.save !== undefined ? item.openSave("", options.save) : item.openWithOptionalPath("")
    }
}
