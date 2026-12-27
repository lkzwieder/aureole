import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The day at a glance. Every figure comes from `aureole summary --json`; this
// file only asks for it, draws it, and says once a day that the budget is spent.
BarWidget {
  id: root
  moduleName: "lkzwieder.aureole"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property var summary: null
  // "" while all is well, "missing" without the app, "failed" on a bad answer.
  property string problem: ""
  property bool popupOpen: false
  property string notifiedDay: ""

  readonly property real remaining: summary ? Number(summary.budgetRemainingSeconds) || 0 : 0
  readonly property bool over: summary !== null && remaining < 0

  function close() { popupOpen = false }

  // A local install lives in ~/.local/bin, which the shell's PATH may lack.
  function withPath(command) {
    return ["bash", "-c", "PATH=\"$HOME/.local/bin:$PATH\"; " + command, "aureole-plugin"]
  }

  function openApp() {
    popupOpen = false
    Quickshell.execDetached(withPath("exec omarchy-launch-or-focus '^aureole$' 'uwsm-app -- aureole open'"))
  }

  function parse(text) {
    try {
      var parsed = JSON.parse(text)
      if (!/^\d{4}-\d{2}-\d{2}$/.test(parsed.today) || !Array.isArray(parsed.apps) || !Array.isArray(parsed.week))
        throw new Error("unexpected summary")
      summary = parsed
      problem = ""
    } catch (e) {
      summary = null
      problem = "failed"
      return
    }
    if (over && notifiedDay !== summary.today) {
      notifiedDay = summary.today
      notifyOver()
    }
  }

  // There is a widget per monitor and the shell restarts, so the day is claimed
  // on disk: mkdir succeeds for one caller only.
  function notifyOver() {
    Quickshell.execDetached(withPath(
      "dir=\"${XDG_STATE_HOME:-$HOME/.local/state}/aureole\"; mkdir -p \"$dir\"; "
      + "mkdir \"$dir/over-budget-$1\" 2>/dev/null || exit 0; "
      + "find \"$dir\" -maxdepth 1 -type d -empty -name 'over-budget-*' ! -name \"over-budget-$1\" -delete; "
      + "omarchy-notification-send --app-name Aureole \"$2\" \"$3\" || rmdir \"$dir/over-budget-$1\"")
      .concat([summary.today, catalog.t("notify.title"),
               catalog.t("notify.body").arg(card.duration(summary.todaySeconds)).arg(card.duration(summary.budgetSeconds))]))
  }

  Commons.Translations { id: catalog; directory: Qt.resolvedUrl("i18n") }

  Process {
    id: reader
    command: root.withPath("command -v aureole >/dev/null || exit 127; exec aureole summary --json")
    stdout: StdioCollector { id: output; waitForEnd: true }
    onExited: function(code) {
      if (code === 0) { root.parse(output.text); return }
      root.summary = null
      root.problem = code === 127 ? "missing" : "failed"
    }
  }

  Timer {
    interval: root.popupOpen ? 5000 : 60000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: reader.running = true
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    active: root.over
    iconComponent: Component {
      Mark { color: button.active ? button.activeColor : button.foreground }
    }
    tooltipText: root.summary
      ? catalog.t("tooltip").arg(card.duration(root.summary.todaySeconds)).arg(card.budgetText)
      : catalog.t(root.problem ? "problem." + root.problem : "loading")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) root.openApp()
      else root.popupOpen = !root.popupOpen
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(340))
    contentHeight: popup.fittedContentHeight(card.implicitHeight)

    Card {
      id: card
      width: parent.width
      summary: root.summary
      problem: root.problem
      strings: catalog
      onOpenRequested: root.openApp()
    }
  }
}
