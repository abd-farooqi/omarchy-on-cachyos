import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// Shows the active phonetic Urdu/Pashto layout while you type, lights up the
// key just pressed, and switches to the Shift or AltGr letters while held.
// Layout data comes from layouts.json, the same file the xkb layouts are
// generated from, so the picture always matches what the keys type.
Item {
  id: root

  property var shell: null
  readonly property string pluginDir: Quickshell.env("HOME") + "/.config/omarchy/plugins/abdullah.keyboard-overlay"
  readonly property int hideAfterMs: 3000

  property var keys: []
  property var layouts: []
  property string activeKeymap: ""
  readonly property var current: layouts.find(l => l.name === activeKeymap) || null

  property bool shiftHeld: false
  property bool altgrHeld: false
  property bool typing: false
  property string pressedLabel: ""
  readonly property bool showing: current !== null && typing

  // 0 plain, 1 Shift, 2 AltGr; AltGr wins when both are held.
  readonly property int level: altgrHeld ? 2 : (shiftHeld ? 1 : 0)
  readonly property var levelNames: ["", "SHIFT", "ALTGR"]
  readonly property color fg: Commons.Color.popups.text
  readonly property color bg: Commons.Color.popups.background
  readonly property var levelColors: [Commons.Color.popups.border, "#e9b44c", "#c678dd"]

  function symbol(label, level) {
    if (!current) return ""
    const entry = current.map[label] || ["", "", ""]
    if (level === 1) return entry[1] || entry[0]
    return entry[level] || ""
  }

  function withAlpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

  function rowKeys(row) { return keys.filter(k => k.row === row) }

  function wake() {
    if (!current) return
    typing = true
    hideTimer.restart()
  }

  function handleLine(line) {
    const parts = String(line).trim().split(" ")
    switch (parts[0]) {
    case "shift": shiftHeld = parts[1] === "1"; if (shiftHeld) wake(); break
    case "altgr": altgrHeld = parts[1] === "1"; if (altgrHeld) wake(); break
    case "activity": wake(); break
    case "key": {
      const code = Number(parts[1])
      const key = keys.find(k => k.code === code)
      if (key) { pressedLabel = key.label; pressTimer.restart() }
      wake()
      break
    }
    }
  }

  FileView {
    path: root.pluginDir + "/layouts.json"
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      try {
        const data = JSON.parse(text())
        root.keys = data.keys
        root.layouts = data.layouts
      } catch (error) {
        console.warn("keyboard-overlay: cannot read layouts.json:", error)
      }
    }
  }

  Process {
    id: keymapQuery
    command: ["hyprctl", "-j", "devices"]
    running: true
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const keyboards = (JSON.parse(text || "{}").keyboards || [])
            .filter(k => !String(k.name).startsWith("hl-virtual"))
          const main = keyboards.find(k => k.main) || keyboards[0]
          if (main) root.activeKeymap = String(main.active_keymap)
        } catch (error) {}
      }
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event || !event.name) return
      if (event.name === "activelayout") {
        const data = String(event.data)
        root.activeKeymap = data.substring(data.indexOf(",") + 1)
        if (!root.current) root.typing = false
      } else if (event.name === "configreloaded") {
        keymapQuery.running = true
      }
    }
  }

  Process {
    command: ["python3", "-I", root.pluginDir + "/KeyboardActivity.py"]
    running: true
    stdout: SplitParser { onRead: line => root.handleLine(line) }
  }

  Timer { id: hideTimer; interval: root.hideAfterMs; onTriggered: root.typing = false }
  Timer { id: pressTimer; interval: 350; onTriggered: root.pressedLabel = "" }

  PanelWindow {
    visible: root.showing
    anchors.bottom: true
    implicitWidth: card.width
    implicitHeight: card.height + Style.space(40)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "abdullah-keyboard-overlay"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}

    Rectangle {
      id: card
      readonly property color tint: root.levelColors[root.level]
      anchors.top: parent.top
      width: column.implicitWidth + Style.space(24)
      height: column.implicitHeight + Style.space(24)
      radius: Style.space(12)
      color: root.withAlpha(root.bg, 0.94)
      border.width: 2
      border.color: tint

      Column {
        id: column
        anchors.centerIn: parent
        spacing: 5

        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: root.current ? root.current.title + (root.level ? "  ·  " + root.levelNames[root.level] : "") : ""
          color: card.tint
          font.pixelSize: 12
          font.bold: true
          font.letterSpacing: 1
        }

        Repeater {
          model: [0, 1, 2, 3]
          delegate: Row {
            required property int modelData
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 5

            Repeater {
              model: root.rowKeys(parent.modelData)
              delegate: Rectangle {
                required property var modelData
                readonly property bool pressed: root.pressedLabel === modelData.label
                readonly property string glyph: root.symbol(modelData.label, root.level)
                width: 54
                height: 48
                radius: 7
                color: pressed ? card.tint : root.withAlpha(card.tint, glyph ? 0.12 : 0.04)
                border.width: 1
                border.color: root.withAlpha(card.tint, glyph ? 0.5 : 0.15)
                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                  anchors { left: parent.left; top: parent.top; leftMargin: 5; topMargin: 3 }
                  text: modelData.label
                  color: pressed ? root.bg : root.fg
                  opacity: 0.6
                  font.pixelSize: 10
                  font.bold: true
                }

                Text {
                  anchors.centerIn: parent
                  anchors.verticalCenterOffset: 3
                  // Lone vowel marks need a carrier to be visible.
                  text: /^[ً-ْٰ]$/.test(glyph) ? "◌" + glyph : glyph
                  color: pressed ? root.bg : root.fg
                  font.pixelSize: 22
                  font.bold: true
                }
              }
            }
          }
        }
      }
    }
  }
}
