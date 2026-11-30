import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Panel {
  id: root
  moduleName: "abdullah.system-health"
  ipcTarget: "omarchy.system-update"
  manageIpc: false
  property var status: ({disks: [], repo: {}, aur: {}, checkedAt: 0, pending: 0, lowSpace: false})
  property string errorText: ""
  readonly property bool busy: collect.running
  function gib(value) { return Commons.I18n.formatNumber(Number(value || 0) / 1073741824, 1) + " GiB" }
  function refresh(check) {
    if (busy) return
    collect.command = ["python", decodeURIComponent(Qt.resolvedUrl("status.py").toString().replace(/^file:\/\//, ""))]
    if (check) collect.command = collect.command.concat(["--check"])
    collect.running = true
  }
  function sourceLabel(source) {
    if (source.error) return source.error
    if (source.packages === undefined || source.packages === null) return "Not checked yet"
    return source.count === 0 ? "Up to date" : source.count + " updates"
  }
  Component.onCompleted: refresh(false)
  onOpenedChanged: if (opened) refresh(false)
  Timer { interval: 60000; running: true; repeat: true; onTriggered: root.refresh(false) }
  Process {
    id: collect
    stdout: StdioCollector {
      onStreamFinished: {
        try { root.status = JSON.parse(text); root.errorText = "" }
        catch (error) { root.errorText = "Could not read system status. Try refreshing." }
      }
    }
    onExited: function(code) { if (code !== 0) root.errorText = "System status check failed." }
  }
  IpcHandler {
    target: "omarchy.system-update"
    function refresh(): void { root.refresh(false) }
    function clear(): void { root.refresh(false) }
    function open(): void { root.open() }
    function close(): void { root.close() }
    function check(): void { root.refresh(true) }
  }
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight
  BarIconButton {
    id: button
    bar: root.bar
    text: root.status.lowSpace ? "󰀦" : "󰋊"
    foreground: root.status.lowSpace ? Commons.Color.urgent : root.bar.foreground
    tooltipText: "Storage & updates"
    onPressed: root.toggle()
  }
  component Caption: Text {
    textFormat: Text.PlainText
    color: Commons.Color.foreground
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    wrapMode: Text.WordWrap
  }
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(390))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(760))
    content: PanelKeyCatcher {
      implicitHeight: column.implicitHeight
      onCloseRequested: root.close()
      onTextKey: function(t) { if (t === "r") root.refresh(true) }
      Column {
        id: column
        width: parent.width
        spacing: Style.space(12)
        Caption { text: "STORAGE & UPDATES"; font.bold: true; color: Commons.Color.accent }
        Repeater {
          model: root.status.disks || []
          Column {
            required property var modelData
            width: column.width
            spacing: Style.space(6)
            Caption { text: modelData.path; font.bold: true }
            Caption {
              width: parent.width
              text: root.gib(modelData.free) + " free / " + root.gib(modelData.total) + " total"
              color: modelData.low ? Commons.Color.urgent : Commons.Color.foreground
              font.pixelSize: Style.font.body
            }
            Rectangle {
              width: parent.width
              height: Style.space(5)
              radius: height / 2
              color: Style.normalFill
              Rectangle {
                width: parent.width * Math.min(1, modelData.percent)
                height: parent.height
                radius: height / 2
                color: modelData.low ? Commons.Color.urgent : Commons.Color.accent
              }
            }
            Caption { text: root.gib(modelData.used) + " used · " + Commons.I18n.formatNumber(modelData.percent * 100, 0) + "%" }
          }
        }
        Caption { visible: root.status.lowSpace; width: parent.width; text: "Low space: keep 10 GiB free on the system drive and 100 MiB on boot partitions."; color: Commons.Color.urgent }
        Button {
          text: "Open Disktree"
          foreground: Commons.Color.foreground
          focusable: true
          onClicked: root.bar.run("disktree")
        }
        PanelSeparator { width: parent.width }
        Caption { text: "UPDATES"; font.bold: true; color: Commons.Color.accent }
        Caption { width: parent.width; text: "Repositories: " + root.sourceLabel(root.status.repo || {}) }
        Caption { width: parent.width; text: "AUR: " + root.sourceLabel(root.status.aur || {}) }
        Caption {
          width: parent.width
          opacity: 0.65
          text: root.status.checkedAt ? "Last check: " + new Date(root.status.checkedAt * 1000).toLocaleString(Qt.locale(Commons.I18n.formatLocale), "d MMM, HH:mm") : "Use Check updates for a fresh repository and AUR check."
        }
        Caption { visible: root.errorText !== ""; width: parent.width; text: root.errorText }
        Row {
          spacing: Style.space(8)
          Button {
            text: root.busy ? "Checking…" : "Check updates"
            enabled: !root.busy
            foreground: Commons.Color.foreground
            focusable: true
            onClicked: root.refresh(true)
          }
          Button {
            text: "Run update"
            enabled: !root.busy && !root.status.lowSpace
            foreground: Commons.Color.foreground
            focusable: true
            onClicked: root.bar.run("omarchy-launch-floating-terminal-with-presentation omarchy-update")
          }
        }
        Caption {
          width: parent.width
          text: ((root.status.repo || {}).packages || []).concat((root.status.aur || {}).packages || []).join("\n")
          visible: text !== ""
          maximumLineCount: 8
          elide: Text.ElideRight
        }
      }
    }
  }
}
