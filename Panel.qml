import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

Panel {
  id: widget
  moduleName: "ram.adguard"
  ipcTarget: "ram.adguard"
  manageIpc: false

  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color urgent: bar ? bar.urgent : Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  // Without these the bar gives the widget zero width and nothing renders.
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // The three tabs. Left and right arrows walk them.
  readonly property var pages: ["overview", "blocked", "filters"]
  property string page: "overview"
  onPageChanged: cursorStop = "run"
  function turnPage(step) {
    var index = Math.max(0, pages.indexOf(page)) + step
    page = pages[Math.max(0, Math.min(pages.length - 1, index))]
  }

  // Keyboard cursor, by name, in the order the controls appear on the tab
  // that is showing. Rows of the lists are stops named after what they hold.
  readonly property var cursorStops: {
    var stops = ["run"], i
    if (page === "blocked") {
      stops.push("window")
      for (i = 0; i < adguard.blockedDomains.length; i++) stops.push("allow:" + adguard.blockedDomains[i].host)
      for (i = 0; i < adguard.allowedDomains.length; i++) stops.push("unallow:" + adguard.allowedDomains[i])
    } else if (page === "filters") {
      stops.push("check")
      for (i = 0; i < adguard.filters.length; i++) stops.push("filter:" + adguard.filters[i].id)
    } else {
      stops.push("dns", "boot")
      if (adguard.updateAvailable) stops.push("update")
      stops.push("restart", "refresh")
    }
    return stops
  }
  property string cursorStop: "run"
  onCursorStopsChanged: if (cursorStops.indexOf(cursorStop) < 0) cursorStop = "run"

  function selectStop(name) { if (cursorStops.indexOf(name) >= 0) cursorStop = name }
  function moveCursor(step) {
    var index = Math.max(0, cursorStops.indexOf(cursorStop)) + step
    cursorStop = cursorStops[Math.max(0, Math.min(cursorStops.length - 1, index))]
  }
  function activateCursor() {
    var stop = cursorStop, colon = stop.indexOf(":")
    var kind = colon < 0 ? stop : stop.slice(0, colon), what = colon < 0 ? "" : stop.slice(colon + 1)
    if (kind === "update") widget.startUpdate()
    else if (kind === "check") adguard.checkUpdates()
    else if (kind === "window") adguard.blockedWindow = adguard.blockedWindow === "recent" ? "today" : "recent"
    else if (kind === "allow") adguard.allow(what)
    else if (kind === "unallow") adguard.unallow(what)
    else if (kind === "filter") adguard.toggleFilter(Number(what))
    else if (kind === "refresh") adguard.refresh()
    else if (!adguard.unitFound) return
    else if (kind === "run") adguard.toggleService()
    else if (kind === "dns") adguard.toggleDns()
    else if (kind === "boot") adguard.toggleBoot()
    else if (kind === "restart") adguard.restart()
  }

  // The terminal opens over the desktop, so the panel gets out of its way.
  function startUpdate() {
    if (!adguard.update()) return false
    widget.close()
    return true
  }

  // Which shield AdguardIcon draws: checked while blocking, struck through
  // while stopped, exclamation mark on failure.
  readonly property string iconFace: adguard.failed ? "failed" : (adguard.active ? "on" : "off")

  // The proxy addresses only matter in manual proxy mode, where apps have
  // to be pointed at them. With system-wide filtering on, AdGuard redirects
  // traffic itself and there is nothing to configure.
  readonly property var infoRows: {
    var rows = []
    if (!adguard.active || !adguard.proxyRunning || adguard.autoFiltering !== "disabled") return rows
    if (adguard.httpAddress !== "") rows.push({label: "HTTP proxy", value: adguard.httpAddress})
    if (adguard.socksAddress !== "") rows.push({label: "SOCKS5 proxy", value: adguard.socksAddress})
    return rows
  }

  // Material glyphs: crossed circle, crossed eye, checked shield. Threats
  // only get a row once there is one to report.
  readonly property var statRows: {
    var rows = [
      {icon: String.fromCodePoint(0xF00AD), label: "Ads", today: adguard.adsToday, total: adguard.adsBlocked},
      {icon: String.fromCodePoint(0xF0209), label: "Trackers", today: adguard.trackersToday, total: adguard.trackersBlocked}
    ]
    if (adguard.threatsBlocked > 0)
      rows.push({icon: String.fromCodePoint(0xF0565), label: "Threats", today: adguard.threatsToday, total: adguard.threatsBlocked})
    return rows
  }

  function localDate(text) {
    var m = /^([0-9]{4})-([0-9]{2})-([0-9]{2})(?: ([0-9]{2}):([0-9]{2}):[0-9]{2})?$/.exec(text)
    return m ? new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4] || 0), Number(m[5] || 0)) : null
  }

  readonly property string sinceText: {
    var day = localDate(adguard.statsSince)
    return day ? "Since " + day.toLocaleDateString(Qt.locale(), "d MMM yyyy") : "Total"
  }

  readonly property string filtersText: {
    var when = localDate(adguard.filtersUpdated)
    if (!when) return "Last change unknown."
    if (adguard.filtersUpdated.slice(0, 10) === adguard.today)
      return "Newest rules from today, " + when.toLocaleTimeString(Qt.locale(), "HH:mm") + "."
    return "Newest rules from " + when.toLocaleDateString(Qt.locale(), "d MMMM yyyy") + "."
  }

  function grouped(n) { return Number(n).toLocaleString(Qt.locale(), "f", 0) }

  Service {
    id: adguard
    settings: widget.settings
    blockedWanted: widget.opened && widget.page === "blocked"
    notifier: widget.firstScreen
  }

  // The bar is drawn once per monitor, so there is one of these per monitor.
  // Only the one on the first screen sends notifications.
  readonly property bool firstScreen: {
    var win = widget.QsWindow.window
    var screens = Quickshell.screens
    return !win || !win.screen || screens.length === 0 || win.screen.name === screens[0].name
  }

  IpcHandler {
    target: widget.ipcTarget
    function open(): void { widget.open() }
    function close(): void { widget.close() }
    function show(): void { widget.open() }
    function hide(): void { widget.close() }
    function toggle(): void { widget.toggle() }
    function refresh(): string { adguard.refresh(); return "ok" }
    function start(): string { adguard.start(); return "ok" }
    function stop(): string { adguard.stop(); return "ok" }
    function toggleService(): string { adguard.toggleService(); return "ok" }
    function enableBoot(): string { adguard.enableAtBoot(); return "ok" }
    function disableBoot(): string { adguard.disableAtBoot(); return "ok" }
    function enableDns(): string { return adguard.setDns(true) ? "ok" : "unavailable" }
    function disableDns(): string { return adguard.setDns(false) ? "ok" : "unavailable" }
    function toggleDns(): string { return adguard.toggleDns() ? "ok" : "unavailable" }
    function version(): string {
      if (adguard.cliVersion === "") return "unknown"
      return adguard.cliVersion + (adguard.updateAvailable ? " (" + adguard.updateVersion + " available)" : "")
    }
    function update(): string { return widget.startUpdate() ? "ok" : "no update available" }
    function checkUpdates(): string { return adguard.checkUpdates() ? "ok" : "unavailable" }
    function filters(): string {
      if (adguard.filterCount < 0) return "unavailable"
      return JSON.stringify({enabled: adguard.filterCount, newest: adguard.filtersUpdated,
                             lists: adguard.filters.map(function(f) { return {id: f.id, on: f.on, title: f.title} })})
    }
    function enableFilter(id: int): string { return adguard.setFilter(id, true) ? "ok" : "unavailable" }
    function disableFilter(id: int): string { return adguard.setFilter(id, false) ? "ok" : "unavailable" }
    function allow(host: string): string { return adguard.allow(host) ? "ok" : "unavailable" }
    function unallow(host: string): string { return adguard.unallow(host) ? "ok" : "unavailable" }
    function showPage(name: string): string {
      if (widget.pages.indexOf(name) < 0) return "unknown page"
      widget.page = name
      widget.open()
      return "ok"
    }
    function status(): string { return adguard.statusText }
    function stats(): string {
      if (!adguard.statsAvailable) return "unavailable"
      return JSON.stringify({since: adguard.statsSince, ads: adguard.adsBlocked,
                             trackers: adguard.trackersBlocked, threats: adguard.threatsBlocked,
                             today: {date: adguard.today, ads: adguard.adsToday,
                                     trackers: adguard.trackersToday, threats: adguard.threatsToday}})
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: widget.bar
    opacity: adguard.active ? 1.0 : 0.5
    // The empty wrapper takes the bar's icon canvas; the bar then measures
    // the shield inside it and centres it like every other bar icon.
    iconComponent: Component {
      Item {
        AdguardIcon {
          x: (parent.width - width) / 2
          y: (parent.height - height) / 2
          iconSize: button.iconSize
          color: widget.foreground
          face: widget.iconFace
        }
      }
    }
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) adguard.toggleService()
      else if (mouseButton === Qt.MiddleButton) adguard.refresh()
      else widget.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: widget
    bar: widget.bar
    open: widget.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(400))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(640))

    onOpenChanged: if (open) adguard.refresh()

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        if (dy !== 0) widget.moveCursor(dy)
        else if (dx !== 0) widget.turnPage(dx)
      }
      onActivateRequested: widget.activateCursor()
      onCloseRequested: widget.close()
      onTabRequested: function(direction) { widget.switchPanel(direction) }

      Column {
        id: column
        anchors.fill: parent
        spacing: Style.space(12)

        // ---------- Hero: shield · status · run switch ----------
        Item {
          id: header
          width: parent.width
          implicitHeight: hero.implicitHeight
          readonly property bool ringVisible: widget.cursorStop === "run"
          function focusHero() { widget.selectStop("run") }

          PanelHero {
            id: hero
            width: parent.width
            title: "AdGuard"
            meta: adguard.statusText
            foreground: widget.foreground
            fontFamily: widget.fontFamily
            iconOpacity: adguard.active ? 1.0 : 0.5
            iconComponent: Component {
              AdguardIcon {
                iconSize: Style.font.display
                color: adguard.failed ? widget.urgent : hero.foreground
                face: widget.iconFace
              }
            }
            trailingControl: Component {
              ToggleSwitch {
                id: runSwitch
                visible: adguard.unitFound
                checked: adguard.active
                busy: adguard.busy && adguard.actionStatus !== ""
                hasCursor: header.ringVisible
                foreground: hero.foreground
                onHovered: function(on) { if (on) header.focusHero() }
                onToggled: adguard.toggleService()

                PanelToolTip {
                  visible: runSwitch.containsMouse
                  text: adguard.active ? "Stop the proxy service" : "Start the proxy service"
                  fontFamily: hero.fontFamily
                }
              }
            }
          }
        }

        // ---------- Tabs ----------
        TabBar {
          width: parent.width
          options: [
            {value: "overview", label: "Overview"},
            {value: "blocked", label: "Blocked"},
            {value: "filters", label: "Filters"}
          ]
          value: widget.page
          foreground: widget.foreground
          fontFamily: widget.fontFamily
          onChanged: function(value) { widget.page = value }
        }

        // ---------- Overview ----------
        Column {
          width: parent.width
          spacing: Style.space(12)
          visible: widget.page === "overview"

          // ---------- Listening addresses ----------
          Column {
            width: parent.width
            spacing: Style.space(4)
            visible: widget.infoRows.length > 0

            Repeater {
              model: widget.infoRows
              Item {
                required property var modelData
                width: column.width
                height: Style.space(16)
                Text {
                  textFormat: Text.PlainText
                  text: modelData.label
                  color: widget.dim
                  font.family: widget.fontFamily
                  font.pixelSize: Style.font.caption
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                  textFormat: Text.PlainText
                  text: adguard.plain(modelData.value, 64)
                  color: widget.foreground
                  font.family: widget.fontFamily
                  font.pixelSize: Style.font.caption
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                }
              }
            }
          }

          // ---------- Blocked-request counts ----------
          // The tab bar already draws a line above; this one only follows the
          // address rows.
          PanelSeparator { width: parent.width; foreground: widget.foreground; visible: adguard.statsAvailable && widget.infoRows.length > 0 }

          // Column heads: the row labels on the left, then today's count and
          // the count over every retained log.
          Item {
            id: statsHead
            width: parent.width
            height: blockedHead.implicitHeight
            visible: adguard.statsAvailable
            // Today's numbers end where this column ends.
            readonly property real todayRight: width - Math.max(sinceHead.implicitWidth, Style.space(72)) - Style.space(16)

            PanelSectionHeader {
              id: blockedHead
              text: "Blocked"
              foreground: widget.foreground
              fontFamily: widget.fontFamily
              anchors.left: parent.left
            }
            PanelSectionHeader {
              text: "Today"
              foreground: widget.foreground
              fontFamily: widget.fontFamily
              x: statsHead.todayRight - width
            }
            PanelSectionHeader {
              id: sinceHead
              text: widget.sinceText
              foreground: widget.foreground
              fontFamily: widget.fontFamily
              anchors.right: parent.right
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: adguard.statsAvailable

            Repeater {
              model: widget.statRows
              Item {
                required property var modelData
                width: column.width
                height: Style.space(20)
                Text {
                  id: statIcon
                  textFormat: Text.PlainText
                  text: modelData.icon
                  color: widget.foreground
                  opacity: 0.8
                  font.family: widget.fontFamily
                  font.pixelSize: Style.font.body
                  width: Style.space(24)
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                  textFormat: Text.PlainText
                  text: modelData.label
                  color: widget.foreground
                  font.family: widget.fontFamily
                  font.pixelSize: Style.font.body
                  anchors.left: statIcon.right
                  anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                  textFormat: Text.PlainText
                  text: widget.grouped(modelData.today)
                  color: widget.foreground
                  font.family: widget.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                  x: statsHead.todayRight - width
                  anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                  textFormat: Text.PlainText
                  text: widget.grouped(modelData.total)
                  color: widget.foreground
                  font.family: widget.fontFamily
                  font.pixelSize: Style.font.body
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                }
              }
            }
          }

          PanelSeparator { width: parent.width; foreground: widget.foreground }

          PanelSectionHeader {
            width: parent.width
            text: "Filtering"
            foreground: widget.foreground
            fontFamily: widget.fontFamily
          }

          SettingSwitch {
            width: parent.width
            title: "DNS filtering"
            caption: !adguard.dnsAvailable ? "Available while the proxy is running."
                     : adguard.dnsEnabled ? "DNS lookups from every app are filtered."
                     : "DNS lookups are not filtered."
            checked: adguard.dnsAvailable && adguard.dnsEnabled
            available: adguard.dnsAvailable
            busy: adguard.dnsBusy
            hasCursor: widget.cursorStop === "dns"
            foreground: widget.foreground
            dim: widget.dim
            fontFamily: widget.fontFamily
            onHovered: function(on) { if (on) widget.selectStop("dns") }
            onToggled: adguard.toggleDns()
          }

          PanelSeparator { width: parent.width; foreground: widget.foreground }

          PanelSectionHeader {
            width: parent.width
            text: "Startup"
            foreground: widget.foreground
            fontFamily: widget.fontFamily
          }

          SettingSwitch {
            width: parent.width
            title: "Start at boot"
            caption: adguard.startsAtBoot
                     ? "The proxy starts with your session."
                     : "Stays running now, but will not start on the next boot."
            checked: adguard.startsAtBoot
            available: adguard.unitFound
            hasCursor: widget.cursorStop === "boot"
            foreground: widget.foreground
            dim: widget.dim
            fontFamily: widget.fontFamily
            onHovered: function(on) { if (on) widget.selectStop("boot") }
            onToggled: adguard.toggleBoot()
          }

          // ---------- Installed version and update ----------
          PanelSeparator { width: parent.width; foreground: widget.foreground; visible: versionRow.visible }

          Item {
            id: versionRow
            width: parent.width
            visible: adguard.cliVersion !== ""
            height: Math.max(versionLabel.implicitHeight, updateButton.visible ? updateButton.implicitHeight : 0)

            Column {
              id: versionLabel
              anchors.left: parent.left
              anchors.right: updateButton.visible ? updateButton.left : parent.right
              anchors.rightMargin: updateButton.visible ? Style.space(12) : 0
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(2)
              Text {
                textFormat: Text.PlainText
                text: "AdGuard CLI v" + adguard.cliVersion
                color: widget.foreground
                font.family: widget.fontFamily
                font.pixelSize: Style.font.body
              }
              Text {
                textFormat: Text.PlainText
                width: parent.width
                text: adguard.updateAvailable
                      ? "v" + adguard.updateVersion + " is available. Updating opens a terminal and restarts the proxy."
                      : "No newer version reported."
                color: widget.dim
                font.family: widget.fontFamily
                font.pixelSize: Style.font.caption
                wrapMode: Text.WordWrap
              }
            }

            Button {
              id: updateButton
              visible: adguard.updateAvailable
              text: "Update"
              iconText: String.fromCodePoint(0xF01DA)
              hasCursor: widget.cursorStop === "update"
              foreground: widget.foreground
              fontFamily: widget.fontFamily
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              onHovered: function(on) { if (on) widget.selectStop("update") }
              onClicked: widget.startUpdate()
            }
          }

          // ---------- Actions ----------
          Row {
            width: parent.width
            spacing: Style.space(8)

            Button {
              text: "Restart"
              iconText: "󰜉"
              enabled: adguard.unitFound && adguard.active
              hasCursor: widget.cursorStop === "restart"
              foreground: widget.foreground
              fontFamily: widget.fontFamily
              onHovered: function(on) { if (on) widget.selectStop("restart") }
              onClicked: adguard.restart()
            }

            Button {
              text: "Refresh"
              iconText: "󰑐"
              iconSpinning: adguard.busy
              hasCursor: widget.cursorStop === "refresh"
              foreground: widget.foreground
              fontFamily: widget.fontFamily
              onHovered: function(on) { if (on) widget.selectStop("refresh") }
              onClicked: adguard.refresh()
            }
          }
        }

        BlockedPage {
          width: parent.width
          visible: widget.page === "blocked"
          widget: widget
          adguard: adguard
        }

        FiltersPage {
          width: parent.width
          visible: widget.page === "filters"
          widget: widget
          adguard: adguard
        }

        // ---------- Footnotes ----------
        Text {
          textFormat: Text.PlainText
          width: parent.width
          // The filter lists row already says when a check is running.
          visible: (adguard.actionStatus !== "" && !adguard.checkingUpdates) || adguard.lastError !== ""
          text: adguard.plain(adguard.lastError !== "" ? adguard.lastError : adguard.actionStatus, 160)
          color: adguard.lastError !== "" ? widget.urgent : widget.dim
          font.family: widget.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          visible: adguard.checked && !adguard.unitFound
          text: "No user unit named " + adguard.plain(adguard.unit, 72) + " was found. Create it, or change the unit name in this widget's settings."
          color: widget.dim
          font.family: widget.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }
      }
    }
  }
}
