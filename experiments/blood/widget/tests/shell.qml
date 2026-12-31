// Loads the bar button the way the bar does, plays the app's states to it and presses it. `load.sh` starts it.
import QtQuick
import Quickshell
import "widget" as Mluva

ShellRoot {
    Window {
        id: window
        visible: true
        width: 160; height: 26
        color: "#1a1b26"
        QtObject {
            id: host
            property bool vertical: false
            property int barSize: 26
            property color foreground: "#c0caf5"
            property string fontFamily: "JetBrains Mono"
            property string tip: ""
            function showTooltip(item, text) { tip = text; }
            function hideTooltip(item) { tip = ""; }
        }
        Mluva.Widget { id: button; bar: host; anchors.centerIn: parent }
    }
    property int turn: 0
    readonly property var turns: [
        () => button.press(), // stopped: starts the app
        () => button.press(), // still starting: nothing
        () => button.press(), // idle: records
        () => button.leave(), // recording: cancels
        () => button.press(), // processing: nothing
        () => button.leave(), // error: quits
        () => {}
    ]
    // The stand-in shows its next state on the word `next`.
    Timer {
        interval: 700; running: true; repeat: true
        onTriggered: {
            if (turn === turns.length) { Qt.quit(); return; }
            console.log("SEEN", button.phase, button.elapsed, button.starting, button.Accessible.name);
            const at = turn;
            window.contentItem.grabToImage(result => { result.saveToFile(Quickshell.env("OUT") + "/" + at + ".png"); turns[at](); turn = at + 1; });
        }
    }
}
