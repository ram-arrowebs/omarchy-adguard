import QtQuick
import Quickshell
import Quickshell.Io

// Polls the adguard-cli user unit through a small helper script and runs
// systemctl and adguard-cli actions. The panel only renders what lives here.
//
// Every child is started under /usr/bin/timeout (see bounded()), which puts
// it in a process group of its own and stops that whole group at the
// deadline or when it is signalled, so a helper's pipeline cannot outlive the
// helper. The timers here are a second, later bound.
//
// The child processes use fixed executable paths, argv arrays, a byte budget
// on what they may print, and a TERM-then-KILL stop if they outlive their
// deadline. Nothing here needs more than the user's own session.
Item {
  id: root

  property var settings: ({})

  property bool unitFound: false
  property string activeState: "unknown"     // active | inactive | failed | activating | ...
  property string enabledState: "unknown"    // enabled | disabled | ...
  property bool proxyRunning: false
  property string httpAddress: ""
  property string socksAddress: ""
  property string autoFiltering: ""
  property string dnsFiltering: ""
  property bool checked: false               // first poll completed

  // Blocked-request counts, read from AdGuard's access log by the helper.
  // The helper keeps no state: it is told how far the log was read last time
  // (_logInode, _logOffset) and answers with the lines added since, or with a
  // full recount when the log was rotated.
  property bool statsAvailable: false
  property string statsSince: ""             // YYYY-MM-DD of the oldest retained log line
  property real adsBlocked: 0
  property real trackersBlocked: 0
  property real threatsBlocked: 0
  // The same three counts for log lines dated `today` (YYYY-MM-DD, the
  // helper's local date).
  property string today: ""
  property real adsToday: 0
  property real trackersToday: 0
  property real threatsToday: 0
  property string _countedDay: ""
  property string _logInode: "0"
  property real _logOffset: 0
  property string lastError: ""
  property string actionStatus: ""

  // Optimistic state so the switches throw the instant you click them;
  // -1 means "follow the real state", 0/1 while an action is in flight.
  property int _desiredActive: -1
  property int _desiredEnabled: -1
  property int _desiredDns: -1
  property int _dnsReadsSinceDone: -1        // -1 while the command runs

  // Where the helper found adguard-cli; one of the two fixed install paths
  // or empty. DNS filtering is switched by running it directly.
  property string cliPath: ""
  readonly property var cliPaths: ["/usr/local/bin/adguard-cli", "/usr/bin/adguard-cli"]

  // The installed filter lists, [{id, on, group, title, updated}], with
  // `updated` as "YYYY-MM-DD HH:MM:SS" local time; how many are switched on
  // (-1 unknown) and when the newest of those last changed.
  property var filters: []
  property int filterCount: -1
  property string filtersUpdated: ""
  // The one list being switched, until AdGuard's own listing is read back.
  property int _filterPending: -1
  property bool _filterPendingOn: false
  property bool _filterPendingDone: false

  // What the Blocked tab shows: the most blocked hosts in `blockedWindow`
  // ("recent" is the last ten minutes) and the hosts the user rules allow.
  // Only read while `blockedWanted`, which the panel sets for that tab.
  property bool blockedWanted: false
  property string blockedWindow: "recent"
  property var blockedDomains: []            // [{host, count}]
  property var allowedDomains: []            // [host]
  property bool blockedLoaded: false
  property string _blockedBuffer: ""
  readonly property string blockedHelperPath: Qt.resolvedUrl("bin/adguard-blocked").toString().replace(/^file:\/\//, "")
  readonly property string rulesHelperPath: Qt.resolvedUrl("bin/adguard-rules").toString().replace(/^file:\/\//, "")
  onBlockedWantedChanged: if (blockedWanted) refreshBlocked()
  onBlockedWindowChanged: { blockedLoaded = false; blockedDomains = []; refreshBlocked() }

  // Desktop notifications when the proxy fails or stops without being asked
  // to from here. `_quietUntil` covers the stops this plugin causes itself.
  // `notifier` is false on all but one of the bar's copies of this widget.
  property bool notifier: true
  readonly property bool notify: notifier && setting("notify", true) !== false
  property real _quietUntil: 0
  function quiet(ms) { _quietUntil = Math.max(_quietUntil, Date.now() + ms) }
  function announce(title, body, urgency) {
    if (!notify) return
    Quickshell.execDetached(["/usr/bin/notify-send", "-a", "AdGuard", "-u", urgency, "--", title, body])
  }
  readonly property string checkLabel: "Checking for updates…"
  readonly property bool checkingUpdates: actionProcess.running && actionStatus === checkLabel

  // Installed version, and the newer one AdGuard says is available, if any.
  property string cliVersion: ""
  property string updateVersion: ""
  readonly property bool updateAvailable: cliPath !== "" && updateVersion !== "" && updateVersion !== cliVersion
  readonly property string updateHelperPath: Qt.resolvedUrl("bin/adguard-update").toString().replace(/^file:\/\//, "")
  readonly property string terminalLauncher: "/usr/bin/omarchy-launch-floating-terminal-with-presentation"

  readonly property bool running: activeState === "active" || activeState === "activating"
  readonly property bool failed: activeState === "failed"
  readonly property bool active: _desiredActive === -1 ? running : (_desiredActive === 1)
  readonly property bool startsAtBoot: _desiredEnabled === -1 ? (enabledState === "enabled") : (_desiredEnabled === 1)
  // AdGuard only reports DNS filtering while the proxy runs, so the switch
  // is only offered then.
  readonly property bool dnsAvailable: cliPath !== "" && proxyRunning && dnsFiltering !== ""
  readonly property bool dnsEnabled: _desiredDns === -1 ? (dnsFiltering === "enabled") : (_desiredDns === 1)
  readonly property bool dnsBusy: _desiredDns !== -1
  readonly property bool busy: statusProcess.running || actionProcess.running

  // A unit name is letters, digits and a few separators ending in .service,
  // never option-shaped. Anything else falls back to the default.
  readonly property string unit: {
    var value = String(setting("unit", "adguard-cli.service"))
    return /^[A-Za-z0-9][A-Za-z0-9_.@:-]{0,63}\.service$/.test(value) ? value : "adguard-cli.service"
  }
  readonly property int refreshIntervalSec: intSetting("refreshIntervalSec", 10, 3, 600)
  readonly property bool showStats: setting("showStats", true) !== false
  onShowStatsChanged: { statsAvailable = false; _logInode = "0"; _logOffset = 0; refresh() }
  readonly property string helperPath: Qt.resolvedUrl("bin/adguard-state").toString().replace(/^file:\/\//, "")

  // Byte budgets for what the children may print. The helper caps its own
  // output; these are defense in depth for the QML side.
  readonly property int maxStatusBytes: 32768
  readonly property int maxErrorBytes: 1024
  property string _statusBuffer: ""
  property string _errorBuffer: ""

  readonly property string statusText: {
    if (!checked) return "Checking…"
    if (!unitFound) return "Service not installed"
    if (failed) return "Service failed"
    if (active && proxyRunning) return "Blocking ads"
    if (active) return "Starting proxy…"
    return "Proxy stopped"
  }

  function setting(name, fallback) {
    var value = settings ? settings[name] : undefined
    return value === undefined || value === null ? fallback : value
  }

  function intSetting(name, fallback, min, max) {
    var n = parseInt(String(setting(name, fallback)), 10)
    if (!isFinite(n)) n = fallback
    return Math.max(min, Math.min(max, n))
  }

  // Strips markup and control characters and caps the length, for strings
  // that end up in a Text the panel renders.
  function plain(text, max) {
    var s = String(text || "").replace(/[<>&\u0000-\u001f\u007f-\u009f‎‏‪-‮⁦-⁩]/g, "")
    return s.length > max ? s.slice(0, max) : s
  }

  // `timeout` becomes the leader of a new process group holding the command
  // and everything it starts. At the deadline, or when this side sends it
  // TERM, it signals the whole group, then KILLs it two seconds later.
  function bounded(seconds, command) {
    return ["/usr/bin/timeout", "-k", "2", "--", String(seconds)].concat(command)
  }

  function refresh() {
    if (statusProcess.running) return
    _statusBuffer = ""
    statusProcess.command = bounded(25, ["/usr/bin/bash", helperPath, unit,
                                         showStats ? _logInode : "nostats", String(Math.floor(_logOffset))])
    statusProcess.running = true
    if (blockedWanted) refreshBlocked()
  }

  function refreshBlocked() {
    if (!blockedWanted || blockedProcess.running) return
    _blockedBuffer = ""
    blockedProcess.command = bounded(12, ["/usr/bin/bash", blockedHelperPath, blockedWindow === "today" ? "today" : "recent"])
    blockedProcess.running = true
  }

  function run(command, label) {
    if (actionProcess.running) return false
    actionStatus = label
    lastError = ""
    _errorBuffer = ""
    actionProcess.command = bounded(85, command)
    actionProcess.running = true
    return true
  }

  function runAction(args, label) {
    return run(["/usr/bin/systemctl", "--user"].concat(args).concat(["--", unit]), label)
  }

  function start() { _desiredActive = 1; runAction(["start"], "Starting…") }
  function stop() { _desiredActive = 0; quiet(15000); runAction(["stop"], "Stopping…") }
  function restart() { _desiredActive = 1; quiet(15000); runAction(["restart"], "Restarting…") }
  function toggleService() { active ? stop() : start() }

  // `disable` without --now: the proxy keeps running for this session and
  // simply does not come back on the next boot. `enable` is the inverse.
  function enableAtBoot() { _desiredEnabled = 1; runAction(["enable"], "Enabling at boot…") }
  function disableAtBoot() { _desiredEnabled = 0; runAction(["disable"], "Disabling at boot…") }
  function toggleBoot() { startsAtBoot ? disableAtBoot() : enableAtBoot() }

  // `adguard-cli config set` writes AdGuard's own config and returns once
  // the running proxy has applied it, a few seconds later while it reloads
  // its filters. The service is not restarted and nothing here needs root.
  function setDns(on) {
    if (!dnsAvailable) return false
    if (!run([cliPath, "config", "set", "dns_filtering.enabled", on ? "true" : "false"],
             on ? "Enabling DNS filtering…" : "Disabling DNS filtering…")) return false
    _desiredDns = on ? 1 : 0
    _dnsReadsSinceDone = -1
    return true
  }
  function toggleDns() { return setDns(!dnsEnabled) }

  // `adguard-cli filters enable|disable <id>` returns once the running proxy
  // has reloaded its rules, about five seconds; nothing is restarted.
  function filterOn(entry) {
    return entry.id === _filterPending ? _filterPendingOn : entry.on === true
  }
  function setFilter(id, on) {
    var known = false
    for (var i = 0; i < filters.length; i++) if (filters[i].id === id) known = true
    if (cliPath === "" || !known) return false
    if (!run([cliPath, "filters", on ? "enable" : "disable", String(id)],
             on ? "Switching the list on…" : "Switching the list off…")) return false
    _filterPending = id
    _filterPendingOn = on
    _filterPendingDone = false
    return true
  }
  function toggleFilter(id) {
    for (var i = 0; i < filters.length; i++)
      if (filters[i].id === id) return setFilter(id, !filterOn(filters[i]))
    return false
  }

  // A lower-case host name or IPv4 address, or "" for anything else.
  function hostName(value) {
    var s = String(value || "")
    return s.length <= 253 && /^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$/.test(s) ? s : ""
  }

  // The rules helper writes one allow rule to AdGuard's user rules, or takes
  // it out, and restarts the proxy, which only reads that file at start.
  function allow(host) {
    var name = hostName(host)
    if (name === "") return false
    if (!run(["/usr/bin/bash", rulesHelperPath, "allow", name, unit], "Allowing " + name + "…")) return false
    quiet(15000)
    return true
  }
  function unallow(host) {
    var name = hostName(host)
    if (name === "") return false
    if (!run(["/usr/bin/bash", rulesHelperPath, "remove", name, unit], "Removing " + name + "…")) return false
    quiet(15000)
    return true
  }

  // `adguard-cli check-update` downloads newer filter lists, userscripts and
  // safe-browsing data, and looks for a newer AdGuard CLI; a newer CLI is only
  // reported, never installed, by this.
  function checkUpdates() {
    if (cliPath === "") return false
    return run([cliPath, "check-update"], checkLabel)
  }

  // The launcher hands its argument to `bash -c`, so both words are quoted.
  function shellQuote(text) { return "'" + String(text).replace(/'/g, "'\\''") + "'" }

  // Opens a terminal that stops the proxy, runs `adguard-cli update` and
  // starts the proxy again. A terminal because the update takes a while,
  // prints what it does, and AdGuard's installer may ask for a password.
  function update() {
    if (!updateAvailable) return false
    quiet(900000)
    Quickshell.execDetached([terminalLauncher,
                             "/usr/bin/bash " + shellQuote(updateHelperPath) + " " + shellQuote(unit)])
    return true
  }

  // One flat object of short strings and booleans; anything else is rejected
  // whole rather than partially applied.
  function word(value, allowed) {
    var s = String(value)
    return allowed.indexOf(s) >= 0 ? s : "unknown"
  }
  function address(value) {
    var s = String(value || "")
    return /^[\[\]0-9A-Fa-f.:]{1,45}:[0-9]{1,5}$/.test(s) ? s : ""
  }
  function versionNumber(value) {
    var s = String(value || "")
    return /^[0-9]{1,4}(\.[0-9]{1,6}){1,3}$/.test(s) ? s : ""
  }
  function onOff(value) {
    var s = String(value || "")
    return (s === "enabled" || s === "disabled") ? s : ""
  }

  function count(value) {
    var n = Number(value)
    return isFinite(n) && n >= 0 && n <= 1e15 ? Math.floor(n) : -1
  }

  // Applied whole or not at all, like the rest of the state.
  function applyStats(stats) {
    if (!showStats || !stats || typeof stats !== "object" || Array.isArray(stats)) {
      if (!showStats) statsAvailable = false
      return
    }
    var inode = String(stats.inode || "")
    var offset = count(stats.offset), ads = count(stats.ads)
    var trackers = count(stats.trackers), threats = count(stats.threats)
    var adsDay = count(stats.todayAds), trackersDay = count(stats.todayTrackers), threatsDay = count(stats.todayThreats)
    if (!/^[0-9]{1,20}$/.test(inode) || offset < 0 || ads < 0 || trackers < 0 || threats < 0
        || adsDay < 0 || trackersDay < 0 || threatsDay < 0) return
    var recount = stats.reset === true || !statsAvailable
    if (recount) {
      var since = String(stats.since || "")
      statsSince = /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(since) ? since : ""
      adsBlocked = ads; trackersBlocked = trackers; threatsBlocked = threats
    } else {
      adsBlocked += ads; trackersBlocked += trackers; threatsBlocked += threats
    }
    // Past midnight the new lines are the whole of the new day so far.
    if (recount || _countedDay !== today) {
      adsToday = adsDay; trackersToday = trackersDay; threatsToday = threatsDay
    } else {
      adsToday += adsDay; trackersToday += trackersDay; threatsToday += threatsDay
    }
    _countedDay = today
    _logInode = inode
    _logOffset = offset
    statsAvailable = true
  }

  function applyState(text) {
    var data
    try { data = JSON.parse(text) } catch (e) { checked = true; lastError = "Could not read service state"; return }
    if (!data || typeof data !== "object" || Array.isArray(data)) { checked = true; lastError = "Could not read service state"; return }
    var was = activeState, known = checked
    unitFound = data.unitFound === true
    activeState = word(data.active, ["active", "inactive", "failed", "activating", "deactivating", "reloading"])
    enabledState = word(data.enabled, ["enabled", "disabled", "static", "masked", "linked", "not-found", "alias", "indirect", "generated", "transient", "enabled-runtime"])
    proxyRunning = data.proxyRunning === true
    httpAddress = address(data.http)
    socksAddress = address(data.socks)
    autoFiltering = onOff(data.autoFiltering)
    dnsFiltering = onOff(data.dnsFiltering)
    cliPath = cliPaths.indexOf(String(data.cli)) >= 0 ? String(data.cli) : ""
    cliVersion = versionNumber(data.version)
    updateVersion = versionNumber(data.updateVersion)
    today = /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(String(data.day)) ? String(data.day) : ""
    applyFilters(data.filters)
    if (known && unitFound && activeState !== was) {
      if (activeState === "failed")
        announce("AdGuard failed", "The proxy service failed. Ads are not being blocked.", "critical")
      else if (activeState === "inactive" && was === "active" && _desiredActive !== 0 && Date.now() > _quietUntil)
        announce("AdGuard stopped", "The proxy service is no longer running.", "normal")
    }
    applyStats(data.stats)
    checked = true
    // Once reality matches what we asked for, go back to following it.
    if (_desiredActive !== -1 && running === (_desiredActive === 1)) _desiredActive = -1
    if (_desiredEnabled !== -1 && (enabledState === "enabled") === (_desiredEnabled === 1)) _desiredEnabled = -1
    // Follow AdGuard again once it agrees, or after two reads past the end
    // of the command if it never does, so the switch cannot stay wrong.
    if (_desiredDns !== -1) {
      if (_dnsReadsSinceDone >= 0) _dnsReadsSinceDone += 1
      if ((dnsFiltering === "enabled") === (_desiredDns === 1) || _dnsReadsSinceDone >= 2) _desiredDns = -1
    }
  }

  // Each entry is checked field by field; a listing with anything odd in it
  // is dropped whole and the panel shows no lists. The list models are only
  // replaced when their content changed, so the panel's rows are not rebuilt
  // on every poll.
  function applyFilters(list) {
    var clean = [], on = 0, newest = ""
    var ok = Array.isArray(list) && list.length <= 100
    for (var i = 0; ok && i < list.length; i++) {
      var entry = list[i]
      var id = entry && typeof entry === "object" ? Number(entry.id) : NaN
      if (!isFinite(id) || id <= 0 || id > 1e9 || Math.floor(id) !== id) { ok = false; break }
      var stamp = /^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}$/.test(String(entry.updated)) ? String(entry.updated) : ""
      clean.push({id: id, on: entry.on === true, group: plain(entry.group, 60),
                  title: plain(entry.title, 120) || ("List " + id), updated: stamp})
      if (entry.on === true) { on += 1; if (stamp > newest) newest = stamp }
    }
    if (!ok) clean = []
    if (JSON.stringify(clean) !== JSON.stringify(filters)) filters = clean
    filterCount = ok ? on : -1
    filtersUpdated = ok ? newest : ""
    if (_filterPendingDone) { _filterPending = -1; _filterPendingDone = false }
  }

  function applyBlocked(text) {
    var data
    try { data = JSON.parse(text) } catch (e) { return }
    if (!data || typeof data !== "object" || !Array.isArray(data.domains) || !Array.isArray(data.allowed)) return
    if (data.window !== blockedWindow) return
    var domains = [], allowed = []
    for (var i = 0; i < data.domains.length && domains.length < 8; i++) {
      var row = data.domains[i]
      var host = row && typeof row === "object" ? hostName(row.host) : ""
      var n = row && typeof row === "object" ? count(row.count) : -1
      if (host !== "" && n > 0) domains.push({host: host, count: n})
    }
    for (var j = 0; j < data.allowed.length && allowed.length < 50; j++) {
      var name = hostName(data.allowed[j])
      if (name !== "") allowed.push(name)
    }
    if (JSON.stringify(domains) !== JSON.stringify(blockedDomains)) blockedDomains = domains
    if (JSON.stringify(allowed) !== JSON.stringify(allowedDomains)) allowedDomains = allowed
    blockedLoaded = true
  }

  // The process signalled is the `timeout` from bounded(), which passes the
  // TERM on to its whole group. The KILL timers below fire well after
  // timeout's own two-second KILL of that group.
  function overflow(proc, timer) {
    proc.signal(15)
    timer.restart()
  }

  Process {
    id: statusProcess
    running: false
    command: []
    stdout: SplitParser {
      splitMarker: ""
      onRead: function(chunk) {
        root._statusBuffer += chunk
        if (root._statusBuffer.length > root.maxStatusBytes) {
          root._statusBuffer = ""
          root.overflow(statusProcess, statusKill)
        }
      }
    }
    onStarted: statusDeadline.restart()
    onExited: function(exitCode) {
      statusDeadline.stop(); statusKill.stop()
      if (exitCode === 0 && root._statusBuffer !== "") root.applyState(root._statusBuffer)
      else { root.checked = true; root.lastError = "State helper failed" }
      root._statusBuffer = ""
    }
  }
  // The helper has a 10s deadline per child and runs under a 25s timeout;
  // this is the outer bound.
  Timer { id: statusDeadline; interval: 30000; onTriggered: root.overflow(statusProcess, statusKill) }
  Timer { id: statusKill; interval: 5000; onTriggered: statusProcess.signal(9) }

  Process {
    id: actionProcess
    running: false
    command: []
    stderr: SplitParser {
      splitMarker: ""
      onRead: function(chunk) {
        root._errorBuffer += chunk
        if (root._errorBuffer.length > root.maxErrorBytes) {
          root._errorBuffer = root._errorBuffer.slice(0, root.maxErrorBytes)
          root.overflow(actionProcess, actionKill)
        }
      }
    }
    onStarted: actionDeadline.restart()
    onExited: function(exitCode) {
      actionDeadline.stop(); actionKill.stop()
      root.actionStatus = ""
      if (root._desiredDns !== -1) root._dnsReadsSinceDone = 0
      if (root._filterPending !== -1) root._filterPendingDone = true
      if (exitCode !== 0) {
        root._desiredActive = -1
        root._desiredEnabled = -1
        root._desiredDns = -1
        root._filterPending = -1
        root._filterPendingDone = false
        var firstLine = String(root._errorBuffer).trim().split("\n")[0]
        root.lastError = firstLine !== "" ? root.plain(firstLine, 160) : "The command failed"
      }
      root._errorBuffer = ""
      // Give systemd a beat to settle before reading the state back.
      settleTimer.restart()
    }
  }
  // check-update downloads filter data, so actions get a longer bound.
  Timer { id: actionDeadline; interval: 90000; onTriggered: root.overflow(actionProcess, actionKill) }
  Timer { id: actionKill; interval: 5000; onTriggered: actionProcess.signal(9) }

  Process {
    id: blockedProcess
    running: false
    command: []
    stdout: SplitParser {
      splitMarker: ""
      onRead: function(chunk) {
        root._blockedBuffer += chunk
        if (root._blockedBuffer.length > root.maxStatusBytes) {
          root._blockedBuffer = ""
          root.overflow(blockedProcess, blockedKill)
        }
      }
    }
    onStarted: blockedDeadline.restart()
    onExited: function(exitCode) {
      blockedDeadline.stop(); blockedKill.stop()
      if (exitCode === 0 && root._blockedBuffer !== "") root.applyBlocked(root._blockedBuffer)
      root._blockedBuffer = ""
    }
  }
  Timer { id: blockedDeadline; interval: 15000; onTriggered: root.overflow(blockedProcess, blockedKill) }
  Timer { id: blockedKill; interval: 5000; onTriggered: blockedProcess.signal(9) }

  Timer {
    id: settleTimer
    interval: 700
    repeat: false
    onTriggered: root.refresh()
  }

  Timer {
    interval: root.refreshIntervalSec * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Component.onDestruction: {
    if (statusProcess.running) statusProcess.signal(15)
    if (actionProcess.running) actionProcess.signal(15)
    if (blockedProcess.running) blockedProcess.signal(15)
  }
}
