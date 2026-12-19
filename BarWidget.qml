import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// A bell that keeps notifications once their toasts are gone, until cleared.
//
// The toasts are Omarchy's own, untouched: its daemon writes each one that
// leaves the screen to history.json, and this copies it into a file of its own.
BarWidget {
  id: root
  moduleName: "thecalamityjoe87.arrivals"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // ------------------------------------------------------------- storage
  readonly property string home: Quickshell.env("HOME") || ""
  readonly property string daemonDir: home + "/.local/state/omarchy/notifications"
  readonly property string stateDir: home + "/.local/state/omarchy/arrivals"
  property bool ready: false
  property var center: Model.emptyState(0)

  // Notifications are private: the folder and file are the user's alone. An
  // atomic write keeps the mode of the file it replaces.
  Process {
    running: root.home !== ""
    command: ["bash", "-c", "umask 077; mkdir -p -- \"$1\" && chmod 700 -- \"$1\" && touch -- \"$1/state.json\" && chmod 600 -- \"$1/state.json\"",
              "arrivals", root.stateDir]
    onExited: function(code) {
      root.ready = code === 0
      if (code === 0) Qt.callLater(root.sync)
      else console.warn("arrivals: cannot use", root.stateDir)
    }
  }

  WatchedFile {
    id: stateFile
    path: root.ready ? root.stateDir + "/state.json" : ""
    onTextChanged: Qt.callLater(root.sync)
  }
  FileView {
    id: stateWriter
    path: root.ready ? root.stateDir + "/state.json" : ""
    preload: false
    atomicWrites: true
    blockWrites: true
  }
  WatchedFile {
    id: history
    path: root.ready ? root.daemonDir + "/history.json" : ""
    onTextChanged: Qt.callLater(root.sync)
  }
  WatchedFile { id: quiet; path: root.home ? root.daemonDir + "/quiet.json" : "" }
  readonly property bool silenced: { var q = Model.parse(quiet.text); return !!q && q.dnd === true }

  // Every monitor's bar has its own copy of this widget, sharing one file. Each
  // change reads the file, changes it and writes it back in one go, so no copy
  // can write over another's.
  function update(change) {
    if (!ready) return
    stateFile.reread()
    var now = Date.now() / 1000
    var stored = Model.parseState(stateFile.text, home)
    // On the first run what is already in the daemon's history counts as seen.
    var next = Model.ingest(stored || Model.emptyState(now), Model.parseHistory(history.text, home), now)
    if (change) next = change(next, now)
    if (next !== stored) stateWriter.setText(Model.serialise(next))
    center = next
  }
  function sync() { update(null) }

  function clearIds(ids) { update(function(state, now) { return Model.clear(state, ids, now) }) }
  function clearAll() { update(Model.clearAll) }
  function clearStack(id) {
    var stack = stackById[id]
    if (stack) clearIds(stack.entries.map(function(entry) { return entry.id }))
  }

  // ------------------------------------------------------------- what to list
  readonly property int total: center.entries.length
  readonly property int fresh: Model.newCount(center)
  readonly property var stacks: Model.groups(center)
  property var shown: ({})
  readonly property var rowIds: Model.rows(stacks, shown)
  readonly property var stackById: {
    var out = {}
    stacks.forEach(function(stack) { out[stack.id] = stack })
    return out
  }
  readonly property var entryById: {
    var out = {}
    center.entries.forEach(function(entry) { out[entry.id] = entry })
    return out
  }

  function toggleStack(id) {
    var stack = stackById[id]
    if (!stack) return
    var next = Object.assign({}, shown)
    next[id] = Model.nextShown(stack.entries.length, shown[id] || 1)
    shown = next
  }

  function stackName(entry) {
    if (!entry) return ""
    var site = Model.siteOf(entry)
    if (site) return site.replace(/^www\./, "")
    if (entry.app === "omarchy-action") return "Omarchy"
    if (Model.anonymous(entry)) return strings.t("app.system")
    return /[A-Z]/.test(entry.app) ? entry.app : entry.app.charAt(0).toUpperCase() + entry.app.slice(1)
  }

  property double nowTick: Date.now()
  Timer {
    interval: 20000
    repeat: true
    running: root.opened
    onTriggered: root.nowTick = Date.now()
  }

  function timeText(ts) {
    var when = new Date(ts * 1000), now = new Date(nowTick)
    var locale = Qt.locale(Commons.I18n.formatLocale)
    var minutes = Math.floor((nowTick / 1000 - ts) / 60)
    if (minutes < 1) return strings.t("time.now")
    if (minutes < 60) return strings.tn("time.minutes", minutes).arg(Commons.I18n.formatNumber(minutes))
    var clock = when.toLocaleTimeString(locale, Locale.ShortFormat)
    if (when.toDateString() === now.toDateString()) return clock
    if (when.toDateString() === new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1).toDateString())
      return strings.t("time.yesterday").arg(clock)
    return when.toLocaleDateString(locale, "d MMM") + " " + clock
  }

  // ------------------------------------------------------------- icons
  readonly property var appLibrary: bar && bar.shell && bar.shell.appLibrary ? bar.shell.appLibrary : null

  // The user's own icon set first, as the dock and the toasts do.
  function themedIcon(name) {
    if (!name) return ""
    var library = appLibrary
    var indexed = library && library.iconIndex ? String(library.iconIndex[name] || "") : ""
    if (indexed && library.userIconsPath && indexed.indexOf(library.userIconsPath) === 0)
      return String(library.iconSource(name) || "")
    return Quickshell.iconPath(name, true) || (indexed ? String(library.iconSource(name) || "") : "")
  }

  function desktopEntry(entry) {
    return DesktopEntries.heuristicLookup(entry.app) || (entry.appIcon ? DesktopEntries.heuristicLookup(entry.appIcon) : null)
  }

  function iconFor(entry) {
    if (!entry || Model.anonymous(entry)) return ""
    var installed = DesktopEntries.applications.values.length   // look again as apps come and go
    var site = Model.siteOf(entry)
    var names = site ? [site, site.split(".").slice(-2)[0]] : []
    names.push(entry.appIcon, entry.app, entry.app.toLowerCase().replace(/[^a-z0-9._-]+/g, "-"))
    for (var i = 0; i < names.length; i++) {
      var found = themedIcon(names[i])
      if (found) return found
    }
    var desktop = desktopEntry(entry)
    return desktop ? themedIcon(String(desktop.icon || "")) : ""
  }

  // ------------------------------------------------------------- clicks
  function clickable(entry) { return !!entry && (!!entry.execArgv || !Model.anonymous(entry)) }

  // The notification's own command if it has one. Otherwise its sender has long
  // let go of it, so the nearest thing: go to the app's window, or open the app
  // or site.
  function activate(entry) {
    if (!clickable(entry)) return
    close()
    if (entry.execArgv) { Util.execArgv(entry.execArgv); return }
    var site = Model.siteOf(entry), desktop = site ? null : desktopEntry(entry)
    var names = site ? [site] : [entry.app]
    if (desktop) names.push(String(desktop.startupClass || ""), String(desktop.id || ""))
    finder.site = site
    finder.desktop = desktop
    finder.command = ["bash", "-c", "for name in \"$@\"; do omarchy-hyprland-focus-app \"$name\" && exit 0; done; exit 1", "focus"]
      .concat(names.filter(function(name) { return name.length > 2 })
                   .map(function(name) { return name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") }))
    finder.running = true
  }

  Process {
    id: finder
    property string site: ""
    property var desktop: null
    onExited: function(code) {
      if (code === 0) return
      if (site) Qt.openUrlExternally("https://" + site + "/")
      else if (desktop) desktop.execute()
    }
  }

  function runAction(entry, index) {
    close()
    Util.execArgv(entry.execActions[index].argv)
  }

  function toggleSilence() { Quickshell.execDetached(["omarchy-shell", "-q", "notifications", "toggleDnd"]) }

  // ------------------------------------------------------------- panel
  property bool opened: false
  // The bar's panel switching reads this back off the widget.
  property bool popoutSwitchClosing: false
  property string cursor: ""

  function open() {
    nowTick = Date.now()
    cursor = ""
    shown = ({})
    sync()
    opened = true
  }
  function close() { opened = false }
  function toggle() { if (opened) close(); else open() }
  function closeForPopoutSwitch() {
    popoutSwitchClosing = true
    close()
    Qt.callLater(function() { root.popoutSwitchClosing = false })
  }

  // Headers are skipped: the keyboard moves between what it can act on.
  function moveCursor(step) {
    var ids = rowIds.filter(function(id) { return id.charAt(0) !== "h" })
    if (!ids.length) return
    var at = ids.indexOf(cursor)
    cursor = ids[at < 0 ? (step > 0 ? 0 : ids.length - 1) : Math.max(0, Math.min(ids.length - 1, at + step))]
  }
  function activateCursor() {
    if (cursor.charAt(0) === "m") toggleStack(cursor.slice(2))
    else activate(entryById[cursor.slice(2)])
  }
  function clearCursor() {
    if (cursor.charAt(0) !== "c") return
    var ids = rowIds.filter(function(id) { return id.charAt(0) === "c" }), at = ids.indexOf(cursor)
    clearIds([cursor.slice(2)])
    ids = rowIds.filter(function(id) { return id.charAt(0) === "c" })
    cursor = ids[Math.min(at, ids.length - 1)] || ""
  }

  readonly property string glyph: silenced ? "\u{F009B}" : fresh > 0 ? "\u{F116B}" : "\u{F009A}"
  readonly property string statusText: {
    var count = fresh > 0 ? strings.tn("status.new", fresh).arg(Commons.I18n.formatNumber(fresh))
              : total > 0 ? strings.t("status.nothingNew") : ""
    return [silenced ? strings.t("status.silenced") : "", count].filter(function(part) { return part }).join(" · ")
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.glyph
    tooltipText: root.opened ? "" : strings.t("title") + (root.statusText ? "\n" + root.statusText : "")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.MiddleButton) root.toggleSilence()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    // Seen once the card has gone, so the marks don't vanish while it fades.
    onVisibleChanged: if (!visible && !root.opened && root.fresh > 0) root.update(Model.markSeen)

    // A plugin's panel can't pass a click on to other widgets' icons, so it
    // leaves the bar uncovered and the bar takes its own clicks.
    mask: Region {
      readonly property bool upright: panel.barPos === "left" || panel.barPos === "right"
      x: panel.barPos === "left" ? panel.barThickness : 0
      y: panel.barPos === "top" ? panel.barThickness : 0
      width: panel.screenW - (upright ? panel.barThickness : 0)
      height: panel.screenH - (upright ? 0 : panel.barThickness)
    }

    content: PanelKeyCatcher {
      anchors.fill: parent
      implicitHeight: column.implicitHeight

      onMoveRequested: function(dx, dy) { if (dy) root.moveCursor(dy) }
      onActivateRequested: root.activateCursor()
      onDeleteRequested: root.clearCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { if (root.bar) root.bar.switchPanelFrom(root, direction) }

      Column {
        id: column
        width: parent.width
        spacing: Style.spacing.panelGap

        PanelHero {
          id: hero
          width: parent.width
          title: strings.t("title")
          meta: root.statusText || strings.t("empty")
          foreground: Commons.Color.popups.text
          iconComponent: Component {
            Text {
              textFormat: Text.PlainText
              text: root.glyph
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.display
            }
          }
          trailingControl: Component {
            Row {
              spacing: Style.space(4)
              Button {
                anchors.verticalCenter: parent.verticalCenter
                iconText: "\u{F009B}"
                selected: root.silenced
                foreground: Commons.Color.popups.text
                tooltipText: root.silenced ? strings.t("action.unsilence") : strings.t("action.silence")
                onClicked: root.toggleSilence()
              }
              Button {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.total > 0
                text: strings.t("action.clearAll")
                fontSize: Style.font.bodySmall
                bordered: true
                foreground: Commons.Color.popups.text
                onClicked: root.clearAll()
              }
            }
          }
        }

        Flickable {
          id: flick
          visible: root.total > 0
          width: parent.width
          height: Math.min(list.implicitHeight, Style.space(520),
                           panel.availableCardHeight - panel.verticalContentInset - hero.height - column.spacing)
          contentHeight: list.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          interactive: contentHeight > height

          function reveal(item) {
            if (item.y < contentY) contentY = item.y
            else if (item.y + item.height > contentY + height) contentY = item.y + item.height - height
          }

          WheelScroll { flickable: flick; stepHeight: Style.space(40) }

          Column {
            id: list
            width: flick.width
            spacing: Style.space(4)

            Repeater {
              // Ids rather than objects, so a change only touches its own rows.
              model: ScriptModel { values: root.opened || panel.visible ? root.rowIds : [] }

              Loader {
                id: slot
                required property string modelData
                readonly property string kind: modelData.charAt(0)
                readonly property string target: modelData.slice(2)
                readonly property bool current: root.cursor === modelData
                width: list.width
                sourceComponent: kind === "h" ? header : kind === "c" ? card : more
                onCurrentChanged: if (current) flick.reveal(slot)

                Component {
                  id: header
                  StackHeader {
                    readonly property var stack: root.stackById[slot.target] || null
                    readonly property var newest: stack ? stack.entries[0] : null
                    name: root.stackName(newest)
                    iconSource: root.iconFor(newest)
                    glyph: newest ? newest.glyph : ""
                    clearText: strings.t("action.clearApp").arg(name)
                    onCleared: root.clearStack(slot.target)
                  }
                }
                Component {
                  id: card
                  NotificationCard {
                    entry: root.entryById[slot.target] || null
                    fresh: !!entry && Model.isNew(entry, root.center.seen)
                    timeText: entry ? root.timeText(entry.ts) : ""
                    clickable: root.clickable(entry)
                    current: slot.current
                    onActivated: root.activate(entry)
                    onActionPressed: function(index) { root.runAction(entry, index) }
                    onCleared: root.clearIds([slot.target])
                  }
                }
                Component {
                  id: more
                  Button {
                    readonly property var stack: root.stackById[slot.target] || null
                    readonly property int hidden: stack ? Math.max(0, stack.entries.length - (root.shown[slot.target] || 1)) : 0
                    text: hidden > 0 ? strings.tn("more", hidden).arg(Commons.I18n.formatNumber(hidden)) : strings.t("less")
                    iconText: hidden > 0 ? "\u{F0140}" : "\u{F0143}"
                    fontSize: Style.font.bodySmall
                    iconSize: Style.font.body
                    verticalPadding: Style.space(3)
                    foreground: Commons.Color.popups.text
                    hasCursor: slot.current
                    onClicked: root.toggleStack(slot.target)
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  ShellIpc {
    target: "thecalamityjoe87.arrivals"
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
    function clear(): void { root.clearAll() }
  }
}
