import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "ScrollModel.js" as ScrollModel
import "HistoryModel.js" as HistoryModel

BarWidget {
  id: root
  moduleName: "abdullah.desktop-status"
  property bool dnd: false
  property bool opened: false
  property var entries: []
  property string historyError: ""
  property string search: ""
  property bool grouped: true
  readonly property var displayedEntries: HistoryModel.filter(entries, search, grouped)

  function refreshStatus() {
    if (!dndProc.running) dndProc.running = true
  }
  function refreshHistory() {
    if (!historyProc.running) historyProc.running = true
  }
  function open() { opened = true; refreshHistory(); refreshStatus() }
  function close() { opened = false }
  function togglePanel() { opened ? close() : open() }
  IpcHandler {
    target: "abdullah.desktop-status"
    function open(): void { root.open() }
    function close(): void { root.close() }
  }

  Component.onCompleted: refreshStatus()
  Timer {
    interval: 15000
    running: true
    repeat: true
    onTriggered: { root.refreshStatus(); if (root.opened) root.refreshHistory() }
  }
  Process {
    id: dndProc
    command: ["omarchy-shell", "notifications", "isDnd"]
    stdout: StdioCollector { onStreamFinished: root.dnd = text.trim() === "on" }
  }
  Process {
    id: toggleDndProc
    command: ["omarchy-shell", "notifications", "toggleDnd"]
    stdout: StdioCollector { onStreamFinished: root.dnd = text.trim() === "on" }
  }
  Process {
    id: historyProc
    command: ["python", decodeURIComponent(Qt.resolvedUrl("history.py").toString().replace(/^file:\/\//, ""))]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var result = JSON.parse(text)
          root.entries = result.entries || []
          root.historyError = result.error || ""
        } catch (error) { root.historyError = "Notification history could not be read." }
      }
    }
    onExited: function(exitCode, exitStatus) {
      if (exitCode !== 0) root.historyError = "Notification history could not be read."
    }
  }

  implicitWidth: bell.implicitWidth
  implicitHeight: bell.implicitHeight
  BarIconButton {
      id: bell
      bar: root.bar
      text: root.dnd ? "󰂛" : "󰂚"
      tooltipText: root.dnd ? "Notifications paused · click for history" : "Notification history"
      onPressed: root.togglePanel()
  }

  KeyboardPanel {
    id: panel
    anchorItem: bell
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keys
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(Style.space(480))

    PanelKeyCatcher {
      id: keys
      anchors.fill: parent
      onCloseRequested: root.close()
      onTextKey: function(text) { if (text === "r") root.refreshHistory() }
      onTabRequested: function(direction) {
        var controls = [dndButton, refreshButton, searchField, groupButton]
        var index = -1
        for (var i = 0; i < controls.length; i++) if (controls[i].activeFocus) index = i
        controls[(index + (direction < 0 ? -1 : 1) + controls.length) % controls.length].forceActiveFocus()
      }
      onMoveRequested: function(dx, dy) {
        historyScroll.contentY = Math.max(0, Math.min(
          Math.max(0, historyScroll.contentHeight - historyScroll.height),
          historyScroll.contentY + dy * Style.space(60)))
      }

      Column {
        id: heading
        width: parent.width
        spacing: Style.space(12)
        Text {
          text: "Notifications"
          color: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.title
          font.bold: true
        }
        Row {
          width: parent.width
          PanelActionButton {
            id: dndButton
            width: parent.width * 0.65
            implicitHeight: Style.space(34)
            iconText: root.dnd ? "Do not disturb: on" : "Do not disturb: off"
            fontSize: Style.font.caption
            focusable: true
            onClicked: if (!toggleDndProc.running) toggleDndProc.running = true
          }
          PanelActionButton {
            id: refreshButton
            width: parent.width * 0.35
            implicitHeight: Style.space(34)
            iconText: "Refresh"
            fontSize: Style.font.caption
            focusable: true
            onClicked: root.refreshHistory()
          }
        }
        PanelSeparator { width: parent.width }
        TextField {
          id: searchField
          width: parent.width
          placeholderText: "Search app, title, or message"
          onTextChanged: root.search = text
        }
        Button {
          id: groupButton
          text: root.grouped ? "Grouped by sender" : "Newest first"
          foreground: Commons.Color.foreground
          fontSize: Style.font.caption
          focusable: true
          onClicked: root.grouped = !root.grouped
        }
      }
      Flickable {
        id: historyScroll
        anchors.top: heading.bottom
        anchors.topMargin: Style.space(12)
        anchors.bottom: footer.top
        anchors.bottomMargin: Style.space(12)
        width: parent.width
        contentWidth: width
        contentHeight: historyColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        maximumFlickVelocity: Style.space(3500)
        flickDeceleration: 1500
        WheelHandler {
          target: null
          acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
          onWheel: function(event) {
            historyScroll.cancelFlick()
            historyScroll.contentY = ScrollModel.scrollPosition(historyScroll.contentY,
              historyScroll.contentHeight, historyScroll.height, event.pixelDelta.y,
              event.angleDelta.y, Style.space(90))
            event.accepted = true
          }
        }
        Column {
          id: historyColumn
          width: parent.width
          spacing: Style.space(8)
          Text {
            visible: root.displayedEntries.length === 0
            width: parent.width
            text: root.historyError || (root.search ? "No matching notifications." : "You're all caught up.\nNotifications will appear here.")
            textFormat: Text.PlainText
            color: Commons.Color.foreground
            opacity: 0.65
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            wrapMode: Text.WordWrap
          }
          Repeater {
            model: root.displayedEntries
            Rectangle {
              required property var modelData
              width: historyColumn.width
              implicitHeight: labels.implicitHeight + Style.space(24)
              color: Style.normalFill
              radius: Style.cornerRadius
              Column {
                id: labels
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Style.space(12)
                spacing: Style.space(5)
                Text {
                  visible: text !== ""
                  width: parent.width
                  text: modelData.groupHeading
                  textFormat: Text.PlainText
                  color: Commons.Color.accent
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  font.bold: true
                  elide: Text.ElideRight
                }
                Text {
                  width: parent.width
                  text: modelData.app + " · " + Qt.formatDateTime(new Date(modelData.timestamp), "ddd h:mm AP")
                  color: Commons.Color.accent
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                }
                Text {
                  width: parent.width
                  text: modelData.summary
                  color: Commons.Color.foreground
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  font.bold: true
                  wrapMode: Text.WordWrap
                  textFormat: Text.PlainText
                }
                Text {
                  width: parent.width
                  visible: text !== ""
                  text: modelData.body
                  color: Commons.Color.foreground
                  opacity: 0.7
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  wrapMode: Text.WordWrap
                  maximumLineCount: 4
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                }
              }
            }
          }
        }
      }
      Text {
        id: footer
        anchors.bottom: parent.bottom
        width: parent.width
        text: root.displayedEntries.length + " of " + root.entries.length + " notifications · Esc to close"
        color: Commons.Color.foreground
        opacity: 0.55
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
    }
  }
}
