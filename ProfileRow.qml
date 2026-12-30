import QtQuick
import QtQuick.Layouts
import qs.sdk
import "Fields.js" as Fields

ListRow {
    id: root

    required property var modelData
    required property int index
    property bool kinds: false
    readonly property var main: popup.main
    readonly property bool linking: main.busy[modelData.uuid] === true || modelData.state === 1

    icon: Fields.icon(modelData.type)
    title: modelData.name
    on: modelData.state > 0 || linking
    busy: linking
    order: index
    key: modelData.uuid
    text: {
        const about = modelData.type === "vpn" ? Fields.SERVICES[modelData.service] || modelData.service : (kinds || modelData.type === "wireguard" ? Fields.typeName(modelData.type, plugin.t) : "");
        const state = linking ? plugin.t("connecting", "Connecting…") : (modelData.state === 2 ? plugin.t("connected", "Connected") : "");
        const address = modelData.state === 2 && modelData.ip4 ? (modelData.ip4.addresses[0] || "").split("/")[0] : "";
        return [state, address, about, modelData.interface].filter((part, at, all) => part !== "" && all.indexOf(part) === at).join(" · ");
    }
    onClicked: popup.open({ "kind": "profile", "uuid": modelData.uuid, "device": modelData.device, "network": "" })

    LiveSwitch {
        main: root.main
        on: root.on
        filled: root.filled
        onToggled: checked => {
            if (checked) root.popup.connect(root.modelData.uuid);
            else root.popup.disconnect(root.modelData.uuid);
        }
    }
}
