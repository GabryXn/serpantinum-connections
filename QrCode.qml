import QtQuick

Rectangle {
    id: root

    property var code: []

    visible: code.length > 0
    color: "white"


    Canvas {
        id: canvas

        anchors.centerIn: parent
        width: parent.width
        height: parent.height
        renderStrategy: Canvas.Cooperative

        onPaint: {
            const draw = getContext("2d");
            draw.clearRect(0, 0, width, height);
            draw.fillStyle = "black";
            const size = root.code.length + 8;
            const unit = Math.floor(width / size);
            const edge = Math.floor((width - unit * root.code.length) / 2);
            for (let y = 0; y < root.code.length; y++)
                for (let x = 0; x < root.code.length; x++)
                    if (root.code[y][x] === "1") draw.fillRect(edge + x * unit, edge + y * unit, unit, unit);
        }

        Connections {
            target: root

            function onCodeChanged() { canvas.requestPaint(); }
        }
    }
}
