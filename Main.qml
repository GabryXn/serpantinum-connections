import QtQuick
import qs as Shell
import qs.sdk

PluginMain {
    id: root

    readonly property bool allowed: plugin !== null && plugin.permissions.has("network") && plugin.permissions.has("exec")
    readonly property var master: Shell.ShellRouter.masterWindow
    property var changed: null

    property bool shown: false
    property bool scanning: false
    readonly property bool wanted: allowed && (shown || pending > 0)
    property var job: null
    property bool missing: false
    property bool arrived: false
    property var net: ({ "running": false })
    property var schema: ({})
    property var prompts: []
    property var waiting: ({})
    property int pending: 0
    property int count: 0
    property var busy: ({})

    readonly property bool ready: job !== null && arrived && net.running === true
    readonly property var devices: ready ? net.devices : []
    readonly property var profiles: ready ? net.profiles : []
    readonly property var adapters: devices.filter(device => device.kind === "wifi" && device.managed)
    readonly property var cards: devices.filter(device => device.kind === "ethernet" && device.managed)

    onWantedChanged: wanted ? start() : stop()
    onScanningChanged: if (job) send({ "do": "scan", "on": scanning })

    function start() {
        if (job) return;
        missing = false;
        arrived = false;
        const current = plugin.run(["python3", "-I", plugin.path + "/nm.py"], {
            "input": true,
            "onLine": line => { if (root.job === current) root.receive(JSON.parse(line)); },
            "onErrorLine": line => plugin.log.warn(line),
            "onExit": code => {
                if (root.job !== current) return;
                root.missing = code === -1;
                root.clear();
                root.arrived = true;
            }
        });
        job = current;
        if (!job) return;
        call("schema", {}, reply => { if (reply.schema) schema = reply.schema; });
        if (scanning) send({ "do": "scan", "on": true });
    }

    function stop() {
        if (job) job.stop();
        clear();
    }

    function clear() {
        job = null;
        arrived = false;
        net = { "running": false };
        prompts = [];
        busy = {};
        pending = 0;
        const open = waiting;
        waiting = {};
        for (const id in open) open[id]({ "error": "stopped", "text": "" });
    }

    function send(message) {
        if (job) job.write(JSON.stringify(message) + "\n");
    }

    function call(what, options, done) {
        if (!job) {
            if (done) done({ "error": "stopped", "text": "" });
            return;
        }
        const id = ++count;
        const long = ["connect", "save", "device"].indexOf(what) >= 0;
        waiting[id] = reply => {
            if (long) pending = Math.max(0, pending - 1);
            if (done) done(reply);
        };
        if (long) pending++;
        send(Object.assign({ "id": id, "do": what }, options));
    }

    function receive(message) {
        if (message.kind === "state") {
            net = message;
            arrived = true;
        } else if (message.kind === "answer") {
            const done = waiting[message.id];
            delete waiting[message.id];
            if (done) done(message);
        } else if (message.kind === "prompt") prompts = prompts.concat([message]);
        else if (message.kind === "closed") prompts = prompts.filter(prompt => prompt.id !== message.id);
    }

    function mark(key, on) {
        const copy = Object.assign({}, busy);
        if (on) copy[key] = true;
        else delete copy[key];
        busy = copy;
    }

    function profile(uuid) {
        return profiles.find(entry => entry.uuid === uuid) || null;
    }

    function device(path) {
        return devices.find(entry => entry.path === path) || null;
    }

    function problem(reply) {
        const known = {
            "permission": plugin.t("error_permission", "You are not allowed to change this"),
            "password": plugin.t("error_password", "The password was not accepted"),
            "refused": plugin.t("error_refused", "The network refused the connection. Check the password."),
            "timeout": plugin.t("error_timeout", "The network did not answer"),
            "dhcp": plugin.t("error_dhcp", "The network gave no address"),
            "address": plugin.t("error_address", "The address settings do not work here"),
            "config": plugin.t("error_config", "The settings do not work with this device"),
            "absent": plugin.t("error_absent", "The network is out of range"),
            "cable": plugin.t("error_cable", "No cable is plugged in"),
            "shared": plugin.t("error_shared", "Sharing could not start. It needs the program dnsmasq."),
            "firmware": plugin.t("error_firmware", "The firmware of this device is missing"),
            "vpn_start": plugin.t("error_vpn_start", "The VPN program could not start"),
            "plugin": plugin.t("error_plugin", "NetworkManager has no plugin for this kind of VPN"),
            "unavailable": plugin.t("error_unavailable", "It is not available right now"),
            "missing": plugin.t("error_missing", "It no longer exists"),
            "file": plugin.t("error_file", "The certificate file was not found"),
            "import": plugin.t("error_import", "This file could not be read"),
            "stopped": plugin.t("error_stopped", "NetworkManager was stopped"),
            "failed": plugin.t("error_failed", "The connection failed")
        };
        if (!reply.error || reply.error === "cancelled") return "";
        if (reply.error === "value") return plugin.t("error_value", "This value does not work: {name}").replace("{name}", reply.text);
        return known[reply.error] || reply.text || known.failed;
    }

    function install() {
        const target = allowed ? master : null;
        if (changed === target) return;
        if (changed && !release()) return;
        if (!target || !free(target)) return;
        target.evictWidgetCache();
        target.componentCache["network"] = popup;
        changed = target;
    }

    function free(target) {
        return !target.isVisible && !target.isClosing && target.currentActive === "hidden" && target.targetActive === "hidden";
    }

    function release() {
        if (!free(changed)) return false;
        delete changed.componentCache["network"];
        changed.evictWidgetCache();
        changed = null;
        return true;
    }

    onAllowedChanged: install()
    onMasterChanged: {
        changed = null;
        install();
    }
    Component.onCompleted: install()
    Component.onDestruction: {
        if (!changed) return;
        delete changed.componentCache["network"];
        const open = changed.widgetCache["network"];
        if (!open) return;
        delete changed.widgetCache["network"];
        changed.widgetCache["p:" + plugin.id + "/network"] = open;
        if (changed.targetActive === "network") changed.switchWidget("hidden", "");
        changed.dropPluginPopups(plugin.id);
    }

    Connections {
        target: root.master

        function onIsVisibleChanged() { root.install(); }
        function onIsClosingChanged() { root.install(); }
        function onCurrentActiveChanged() { root.install(); }
        function onTargetActiveChanged() { root.install(); }
    }

    Component {
        id: popup

        ConnectionsPopup {
            main: root
        }
    }
}
