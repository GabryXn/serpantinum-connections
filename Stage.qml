import QtQuick

Item {
    id: root

    required property real distance
    property bool sideways: false
    property bool late: false
    property Item front: null

    function show(file, given, way) {
        const old = front;
        const next = old === first ? second : first;
        front = file === "" ? null : next;
        if (old) old.go(way);
        if (front) front.come(Qt.resolvedUrl(file), given, way, old !== null || late);
    }

    function reset() {
        front = null;
        first.clear();
        second.clear();
    }

    component Slot: Loader {
        id: slot

        property real shift: 0
        property real away: 0
        property int wait: 0

        anchors.fill: parent
        enabled: root.front === slot
        opacity: 0
        visible: source != ""
        layer.enabled: visible && opacity < 1
        transform: Translate {
            x: root.sideways ? slot.shift : 0
            y: root.sideways ? 0 : slot.shift
        }

        function come(file, given, way, after) {
            leave.stop();
            wait = after ? 90 : 0;
            opacity = 0;
            shift = way * root.distance;
            setSource(file, given);
            arrive.restart();
        }

        function go(way) {
            arrive.stop();
            away = -way * root.distance;
            leave.restart();
        }

        function clear() {
            arrive.stop();
            leave.stop();
            opacity = 0;
            source = "";
        }

        SequentialAnimation {
            id: arrive

            PauseAnimation { duration: slot.wait }
            ParallelAnimation {
                NumberAnimation { target: slot; property: "opacity"; to: 1; duration: 200; easing.type: Easing.OutCubic }
                Spring { target: slot; property: "shift"; to: 0 }
            }
        }

        SequentialAnimation {
            id: leave

            ParallelAnimation {
                NumberAnimation { target: slot; property: "opacity"; to: 0; duration: 100; easing.type: Easing.OutCubic }
                NumberAnimation { target: slot; property: "shift"; to: slot.away; duration: 100; easing.type: Easing.InCubic }
            }
            ScriptAction { script: slot.source = "" }
        }
    }

    Slot { id: first }
    Slot { id: second }
}
