import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// What the bar icon opens: a pocket version of the observatory.
Column {
  id: root
  property var summary: null
  property string problem: ""
  required property var strings
  signal openRequested()

  readonly property color ink: Commons.Color.popups.text
  readonly property color dim: Util.alpha(ink, 0.6)
  readonly property color faint: Util.alpha(ink, 0.12)
  readonly property color accent: Commons.Color.accent
  readonly property real today: number("todaySeconds")
  readonly property real budget: Math.max(1, number("budgetSeconds"))
  readonly property real remaining: number("budgetRemainingSeconds")
  readonly property bool over: summary !== null && remaining < 0
  readonly property string budgetText: strings.t(over ? "budget.over" : "budget.left").arg(duration(Math.abs(remaining)))
  readonly property var apps: summary ? summary.apps.slice(0, 5) : []
  readonly property var week: summary ? summary.week.slice(-7) : []
  readonly property real weekMax: week.reduce(function(top, day) { return Math.max(top, Number(day.seconds) || 0) }, 1)

  function number(key) { return summary ? Number(summary[key]) || 0 : 0 }

  function duration(seconds) {
    var minutes = Math.floor((Number(seconds) || 0) / 60)
    if (minutes < 1) return seconds > 0 ? "<1m" : "0m"
    if (minutes < 60) return minutes + "m"
    return Math.floor(minutes / 60) + "h " + String(minutes % 60).padStart(2, "0") + "m"
  }

  function dayName(iso) {
    var parts = String(iso).split("-")
    return Qt.locale(Commons.I18n.formatLocale).toString(new Date(parts[0], parts[1] - 1, parts[2]), "ddd")
  }

  spacing: Style.space(12)

  component Label: Text {
    textFormat: Text.PlainText
    color: root.ink
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    elide: Text.ElideRight
  }

  component Meter: Rectangle {
    property real fraction: 0
    property color fill: root.accent
    height: Style.space(4)
    radius: height / 2
    color: root.faint
    Rectangle {
      anchors.left: parent.left
      width: parent.width * Math.max(0, Math.min(1, parent.fraction))
      height: parent.height
      radius: parent.radius
      color: parent.fill
    }
  }

  // A label at each end of the line.
  component Pair: Item {
    property alias startText: start.text
    property alias endText: end.text
    property alias startColor: start.color
    property alias startSize: start.font.pixelSize
    property alias startBold: start.font.bold
    property alias endColor: end.color
    width: parent.width
    implicitHeight: Math.max(start.implicitHeight, end.implicitHeight)
    Label {
      id: start
      anchors { left: parent.left; right: end.left; rightMargin: Style.space(8); baseline: end.baseline }
      horizontalAlignment: Text.AlignLeft
    }
    Label { id: end; anchors { right: parent.right; bottom: parent.bottom } }
  }

  Label {
    visible: root.summary === null
    width: parent.width
    wrapMode: Text.Wrap
    text: root.strings.t(root.problem ? "problem." + root.problem : "loading")
  }

  Column {
    visible: root.summary !== null
    width: parent.width
    spacing: Style.space(14)

    Column {
      width: parent.width
      spacing: Style.space(2)
      Pair {
        startText: root.duration(root.today)
        startSize: Style.font.body * 2
        startBold: true
        endText: root.strings.t("today")
        endColor: root.dim
      }
      Label {
        width: parent.width
        horizontalAlignment: Text.AlignLeft
        wrapMode: Text.Wrap
        color: root.summary && root.summary.trackerOnline ? root.dim : Commons.Color.urgent
        text: {
          if (!root.summary) return ""
          if (!root.summary.trackerOnline) return root.strings.t("offline")
          if (!root.summary.liveActive) return root.strings.t("away")
          var app = root.summary.apps.find(function(a) { return a.id === root.summary.liveApp })
          return root.strings.t("now").arg(String(app ? app.name : root.summary.liveApp).slice(0, 60))
        }
      }
    }

    Column {
      width: parent.width
      spacing: Style.space(5)
      Pair {
        startText: root.budgetText
        startColor: root.over ? Commons.Color.urgent : root.ink
        startBold: true
        endText: root.strings.t("budget.total").arg(root.duration(root.budget))
        endColor: root.dim
      }
      Meter {
        width: parent.width
        fraction: root.today / root.budget
        fill: root.over ? Commons.Color.urgent : (fraction >= 0.75 ? Commons.Color.warning : root.accent)
      }
    }

    Column {
      width: parent.width
      spacing: Style.space(5)
      Pair {
        startText: root.strings.t("focus").arg(Commons.I18n.formatNumber(root.number("focusScore")))
        startBold: true
        endText: root.strings.t("deep").arg(root.duration(root.number("deepSeconds")))
        endColor: root.dim
      }
      Meter { width: parent.width; fraction: root.number("focusScore") / 100 }
    }

    Column {
      visible: root.apps.length > 0
      width: parent.width
      spacing: Style.space(6)
      Repeater {
        model: root.apps
        delegate: Column {
          required property var modelData
          width: parent.width
          spacing: Style.space(2)
          Pair {
            startText: String(modelData.name).slice(0, 60)
            endText: root.duration(modelData.seconds)
            endColor: root.dim
          }
          Meter {
            width: parent.width
            height: Style.space(2)
            fraction: (Number(modelData.seconds) || 0) / Math.max(1, root.today)
          }
        }
      }
    }

    Row {
      width: parent.width
      Repeater {
        model: root.week
        delegate: Column {
          required property var modelData
          required property int index
          readonly property bool isToday: index === root.week.length - 1
          width: parent.width / 7
          spacing: Style.space(3)
          Item {
            width: parent.width
            height: Style.space(44)
            Rectangle {
              anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
              width: Style.space(18)
              height: Math.max(2, parent.height * (Number(modelData.seconds) || 0) / root.weekMax)
              radius: Style.space(2)
              color: isToday ? root.accent : Util.alpha(root.ink, 0.3)
            }
          }
          Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.dayName(modelData.date)
            color: isToday ? root.ink : root.dim
            font.pixelSize: Style.font.body * 0.85
          }
        }
      }
    }
  }

  Button {
    visible: root.problem !== "missing"
    width: parent.width
    bordered: true
    foreground: root.ink
    text: root.strings.t("open")
    onClicked: root.openRequested()
  }
}
