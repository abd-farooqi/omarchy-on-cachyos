import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "abdullah.waycorrect"

  property bool enabled: false
  readonly property string waycorrectBin: Quickshell.env("HOME") + "/.local/bin/waycorrect"

  function refresh() {
    if (!statusProc.running) statusProc.running = true
  }

  function toggle() {
    if (!toggleProc.running) toggleProc.running = true
  }

  IpcHandler {
    target: "abdullah.waycorrect"
    function toggle(): void { root.toggle() }
    function refresh(): void { root.refresh() }
  }

  Component.onCompleted: refresh()

  Timer {
    interval: 15000
    running: true
    repeat: true
    onTriggered: root.refresh()
  }

  Process {
    id: statusProc
    command: [root.waycorrectBin, "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.enabled = text.trim() === "on"
    }
  }

  Process {
    id: toggleProc
    command: [root.waycorrectBin, "toggle"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.enabled = text.trim() === "on"
    }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    bar: root.bar
    text: "󰓆"
    opacity: root.enabled ? 1.0 : 0.4
    tooltipText: root.enabled ? "Autocorrect ON · click to pause" : "Autocorrect paused · click to enable"
    onPressed: root.toggle()

    Behavior on opacity {
      NumberAnimation {
        duration: Style.duration(120)
        easing.type: Easing.OutCubic
      }
    }
  }
}
