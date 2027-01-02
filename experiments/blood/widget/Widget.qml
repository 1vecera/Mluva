// The button of Mluva Blood in the Omarchy bar. `mluva-blood watch` writes one line of JSON for every change;
// clicks run one word of the same program. The recorder on the screen is drawn by the app itself.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
// From Qt 6.12 a bare Color is QtQuick's own type, not the shell singleton, so name it through the module.
import qs.Commons as Commons
import qs.Ui

BarWidget {
    id: root
    moduleName: "mluva.blood"
    property string phase: "stopped"
    property int elapsed: 0
    property bool failed: false
    property bool starting: false
    // The installer writes the full path here.
    readonly property string program: setting("command", "mluva-blood")
    readonly property bool active: phase === "preparing" || phase === "recording"
    readonly property var labels: ({
        "stopped": "Mluva off", "idle": "Mluva", "preparing": "Preparing",
        "recording": "REC", "processing": "Transcribing", "error": "Mluva error"
    })
    readonly property var help: ({
        "stopped": "Mluva Blood is not running. Click: start it.",
        "idle": "Mluva Blood is ready. Left: record to the clipboard. Middle: open latest. Right: quit.",
        "preparing": "Preparing the microphone. Right: cancel.",
        "recording": "Recording. Left: stop. Middle: open latest. Right: cancel.",
        "processing": "Transcribing. Middle: open latest. Right: cancel.",
        "error": "The last recording failed. Left: record. Middle: open Mluva for details."
    })
    readonly property string tooltip: failed ? "Mluva Blood did not answer. Start it again." : help[phase]
    readonly property string clock: Math.floor(elapsed / 60).toString().padStart(2, "0") + ":" + (elapsed % 60).toString().padStart(2, "0")

    implicitWidth: vertical ? barSize : content.implicitWidth + 16
    implicitHeight: barSize
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: phase === "recording" ? "Recording · " + elapsed + " seconds · Stop dictation" : labels[phase]
    Accessible.description: tooltip
    Accessible.onPressAction: press()
    Keys.onSpacePressed: press()
    Keys.onReturnPressed: press()
    Keys.onEscapePressed: if (active || phase === "processing") say("cancel")

    // Reads one line of `watch`. An unknown phase or a broken line counts as stopped.
    function hear(line) {
        let state = {};
        try { state = JSON.parse(line) || {}; } catch (error) {}
        phase = Object.prototype.hasOwnProperty.call(labels, state.phase) ? state.phase : "stopped";
        elapsed = Number.isInteger(state.elapsed) ? Math.max(0, Math.min(86400, state.elapsed)) : 0;
        if (phase !== "stopped") { starting = false; failed = false; }
    }
    function say(word) {
        if (speaker.running) return;
        failed = false;
        speaker.command = [program, word];
        speaker.running = true;
    }
    function press() {
        if (phase === "stopped") {
            if (starting) return;
            failed = false;
            starting = true;
            patience.restart();
            // Through the desktop file, so that the app has its own name and outlives the bar.
            Quickshell.execDetached(["uwsm-app", "--", "cz.mluva.Blood.desktop:background"]);
        } else if (phase !== "processing" && phase !== "preparing") say("record");
    }
    function leave() {
        if (active || phase === "processing") say("cancel");
        else if (phase !== "stopped") say("quit");
    }

    Timer { id: patience; interval: 10000; onTriggered: if (root.starting) { root.starting = false; root.failed = true; } }
    Process {
        id: watcher
        command: [root.program, "watch"]
        running: true
        stdout: SplitParser { onRead: line => root.hear(line) }
        onExited: { root.hear("{}"); again.restart(); }
    }
    Timer { id: again; interval: 2000; onTriggered: watcher.running = true }
    Process { id: speaker; onExited: code => root.failed = code !== 0 }

    Row {
        id: content
        anchors.centerIn: parent
        spacing: 4
        RecordingLight {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.phase === "recording"
            active: visible
            ink: Commons.Color.urgent
            Accessible.ignored: true
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: !(root.vertical && root.phase === "recording")
            text: root.vertical ? "M" : root.starting ? "Starting" : root.phase === "recording" ? root.clock : root.labels[root.phase]
            opacity: root.phase === "stopped" && !root.starting ? 0.6 : 1
            color: root.phase === "error" || root.failed ? Commons.Color.urgent : root.bar ? root.bar.foreground : Commons.Color.foreground
            font.family: root.bar && root.bar.fontFamily ? root.bar.fontFamily : Style.font.family
            font.pixelSize: root.vertical ? 10 : 12
            textFormat: Text.PlainText
        }
    }
    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.color: Commons.Color.accent
        radius: 2
        visible: root.activeFocus
    }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onEntered: if (root.bar) root.bar.showTooltip(root, root.tooltip)
        onExited: if (root.bar) root.bar.hideTooltip(root)
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) root.leave();
            else if (mouse.button === Qt.MiddleButton) root.say("latest");
            else root.press();
        }
    }
}
