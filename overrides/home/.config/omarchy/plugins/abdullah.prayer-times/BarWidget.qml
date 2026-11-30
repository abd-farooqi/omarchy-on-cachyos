import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

BarWidget {
  id: root
  moduleName: "abdullah.prayer-times"
  property string city: ""
  property var location: null
  property var days: []
  property string loadedDay: ""
  property string errorText: ""
  property string savedCity: ""
  property string savedCountry: ""
  property string updatedAt: ""
  property date now: new Date()
  readonly property var utcOffset: location && location.timezone ? location.timezone.offset : undefined
  readonly property var display: Model.display(days, now, city, errorText, utcOffset)
  property bool opened: false
  function open() { opened = true }
  function close() { opened = false }
  function togglePanel() { opened = !opened }
  IpcHandler {
    target: "abdullah.prayer-times"
    function open(): void { root.open() }
    function close(): void { root.close() }
  }

  function refresh() {
    runCalendar(["--refresh"])
  }
  function runCalendar(arguments) {
    if (calendarProc.running) return
    calendarProc.command = ["python", decodeURIComponent(Qt.resolvedUrl("calendar.py").toString().replace(/^file:\/\//, ""))].concat(arguments || [])
    calendarProc.running = true
  }

  Component.onCompleted: runCalendar([])

  SystemClock {
    precision: SystemClock.Minutes
    onDateChanged: {
      root.now = date
      if (root.loadedDay !== Model.dayKey(date, root.utcOffset)) root.runCalendar([])
    }
  }

  Timer {
    interval: 3600000
    running: true
    repeat: true
    onTriggered: root.runCalendar([])
  }

  Process {
    id: calendarProc
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var result = JSON.parse(text)
          root.city = result.city || ""
          root.savedCity = result.savedCity || ""
          root.savedCountry = result.savedCountry || ""
          root.days = result.days || []
          root.location = {timezone: {offset: result.offset}}
          root.updatedAt = result.updatedAt || ""
          root.errorText = result.error || ""
          root.loadedDay = Model.dayKey(root.now, root.utcOffset)
        } catch (error) { root.errorText = "Could not read saved prayer times." }
      }
    }
  }


  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.display.text
    tooltipText: ""
    fontSize: Style.font.caption
    horizontalMargin: 8
    onPressed: root.togglePanel()
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keys
    contentWidth: panel.fittedContentWidth(Style.space(340))
    contentHeight: panel.fittedContentHeight(content.implicitHeight)

    PanelKeyCatcher {
      id: keys
      anchors.fill: parent
      onCloseRequested: root.close()

      Column {
        id: content
        width: parent.width
        spacing: Style.space(12)

        Text {
          text: "PRAYER TIMES"
          color: Commons.Color.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.letterSpacing: 1.5
          font.bold: true
        }
        Text {
          width: parent.width
          text: root.city || "Detecting your city..."
          textFormat: Text.PlainText
          color: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.title
          font.bold: true
          elide: Text.ElideRight
        }
        Text {
          text: (root.display.date || Qt.formatDate(root.now, "d MMM yyyy")) + "  /  Hanafi"
          color: Commons.Color.foreground
          opacity: 0.65
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
        Text {
          width: parent.width
          text: root.display.countdown || ""
          textFormat: Text.PlainText
          color: Commons.Color.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          visible: text !== ""
        }
        PanelSeparator { width: parent.width }
        Column {
          width: parent.width
          spacing: Style.space(4)
          Repeater {
            model: root.display.rows
            Rectangle {
              required property var modelData
              readonly property bool upcoming: modelData.name === root.display.next
              width: content.width
              height: Style.space(42)
              radius: Style.cornerRadius
              color: upcoming ? Style.selectedAccentFill : "transparent"
              Text {
                anchors.left: parent.left
                anchors.leftMargin: Style.space(12)
                anchors.verticalCenter: parent.verticalCenter
                text: modelData.name + (parent.upcoming ? "  / NEXT" : "")
                color: parent.upcoming ? Commons.Color.accent : Commons.Color.foreground
                opacity: modelData.name === "Sunrise" ? 0.55 : 1
                font.family: Style.font.family
                font.pixelSize: Style.font.body
                font.bold: parent.upcoming
              }
              Text {
                anchors.right: parent.right
                anchors.rightMargin: Style.space(12)
                anchors.verticalCenter: parent.verticalCenter
                text: modelData.time
                color: parent.upcoming ? Commons.Color.accent : Commons.Color.foreground
                opacity: modelData.name === "Sunrise" ? 0.55 : 1
                font.family: Style.font.family
                font.pixelSize: Style.font.body
                font.bold: parent.upcoming
              }
            }
          }
        }
        Text {
          width: parent.width
          visible: root.errorText !== "" || !root.display.rows.length
          text: root.errorText || "Loading prayer times..."
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          color: Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
        PanelSeparator { width: parent.width }
        Text {
          width: parent.width
          text: "Saved city · Karachi method / Hanafi\nPrayer start times, not mosque jamaat times."
          color: Commons.Color.foreground
          opacity: 0.55
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }
        PanelActionButton {
          width: parent.width
          implicitHeight: Style.space(34)
          iconText: calendarProc.running ? "Updating..." : "Refresh saved timetable"
          enabled: !calendarProc.running
          fontSize: Style.font.caption
          focusable: true
          onClicked: root.refresh()
        }
        Text {
          width: parent.width
          text: root.updatedAt ? "Updated " + new Date(root.updatedAt).toLocaleString(Qt.locale(Commons.I18n.formatLocale), "d MMM, HH:mm") : "No timetable saved yet"
          textFormat: Text.PlainText
          color: Commons.Color.foreground
          opacity: 0.6
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
        Row {
          width: parent.width
          spacing: Style.space(8)
          TextField { id: cityField; width: (parent.width - parent.spacing) / 2; placeholderText: root.savedCity || "City" }
          TextField { id: countryField; width: (parent.width - parent.spacing) / 2; placeholderText: root.savedCountry || "Country" }
        }
        Row {
          spacing: Style.space(8)
          Button {
            text: "Save city"
            enabled: !calendarProc.running && cityField.text.trim() !== "" && countryField.text.trim() !== ""
            foreground: Commons.Color.foreground
            focusable: true
            onClicked: root.runCalendar(["--city", cityField.text, "--country", countryField.text])
          }
          Button {
            text: "Detect by IP"
            enabled: !calendarProc.running
            foreground: Commons.Color.foreground
            focusable: true
            onClicked: root.runCalendar(["--detect"])
          }
        }
      }
    }
  }
}
