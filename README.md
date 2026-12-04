# AdGuard — Omarchy plugin

![The AdGuard panel](preview.png)

[AdGuard CLI](https://adguard.com/kb/adguard-for-linux/) status in the
Omarchy bar. A shield icon shows whether the ad-blocking proxy is running;
click it for a panel with three tabs: **Overview** starts or stops the service,
counts what was blocked today and switches DNS filtering; **Blocked** lists the
most blocked domains and allows one with a click; **Filters** switches each
filter list on or off and fetches newer ones.

- **Icon** — a checked shield while blocking, a dimmed struck-through
  shield when stopped, a shield with an exclamation mark if the service
  failed. Drawn as vector paths, so it stays sharp at any display scale.
- **Left click** opens the panel. **Right click** toggles the service.
  **Middle click** refreshes.
- **Run switch** starts or stops the systemd user unit.
- **DNS filtering** switches AdGuard's system-wide DNS filtering on or off
  (`adguard-cli config set dns_filtering.enabled`). The running proxy applies
  it in a few seconds, without restarting the service. Offered only while the proxy is running.
- **Update** appears beside the installed version when AdGuard announces a
  newer AdGuard CLI. It opens an Omarchy terminal that stops the proxy (AdGuard
  does not update while it runs), runs `adguard-cli update --verbose`, and
  starts the proxy again, also if the update fails or you press Ctrl-C.
- **Start at boot** enables or disables the unit. Turning it off leaves the
  proxy running for this session; it simply does not start next time.
- **Blocked counts** — ads, trackers and threats blocked today, and since
  the oldest line AdGuard still keeps in its access log. The threats row only
  appears once there is a threat to count. AdGuard CLI has no statistics
  command, so these are counted from that log: each blocked request names the
  filter list that matched, and lists in AdGuard's *Privacy* group count as
  trackers, *Security* as threats, everything else as ads. The totals cover
  the retained logs (ten rotations of 10 MB), not all time.
- **Blocked tab** — the eight domains AdGuard blocked most often in the last
  ten minutes or today, which is where to look when a site stops working.
  **Allow** adds `@@||domain^$important` to AdGuard's user rules
  (`~/.local/share/adguard-cli/user.txt`) and restarts the proxy, because
  AdGuard only reads that file when it starts. Allowed domains are listed
  below with **Remove**, which switches the rule off by turning it into a
  comment (`!@||domain^$important`) and restarts the proxy; allowing the
  domain again switches the same line back on. Rules written by
  [adguard-tray](https://github.com/RiDDiX/adguard-tray) are listed too.
- **Filters tab** — a switch for every installed filter list
  (`adguard-cli filters enable | disable <id>`, applied by the running proxy
  in about five seconds), how many are on and when the newest last changed.
  **Check** runs `adguard-cli check-update`, which has AdGuard download newer
  filter lists, userscripts and safe-browsing data and look for a newer
  AdGuard CLI.
- **Notifications** when the proxy service fails, or stops without being
  asked to from the panel.
- **Proxy addresses** are shown only in manual proxy mode, where apps have to
  be pointed at them. With system-wide filtering on there is nothing to set up.
- **Restart** and **Refresh** buttons. Up and down arrows walk the controls,
  left and right the tabs, Enter activates.

## Requirements

- Omarchy 4 (the Quickshell-based `omarchy-shell`)
- [AdGuard CLI](https://adguard.com/kb/adguard-for-linux/installation/)
  installed and configured (`adguard-cli configure`)
- A systemd **user** unit that runs `adguard-cli start --no-fork`. One is in
  [`contrib/adguard-cli.service`](contrib/adguard-cli.service):

  ```bash
  mkdir -p ~/.config/systemd/user
  cp contrib/adguard-cli.service ~/.config/systemd/user/
  systemctl --user daemon-reload
  systemctl --user enable --now adguard-cli.service
  ```

  The unit passes `--pid-file` so `adguard-cli status` and `adguard-cli stop`
  still recognise the service-managed proxy. AdGuard keeps its state under
  `~/.local/share/adguard-cli`, so nothing needs root.

Nothing else: `jq`, `systemctl` and the coreutils the helper uses are already
on a stock Omarchy install. The helper looks for `adguard-cli` at
`/usr/local/bin/adguard-cli` (where AdGuard's installer puts it) or
`/usr/bin/adguard-cli`; it does not search `PATH`.

## Install

```bash
omarchy plugin add https://github.com/ram-arrowebs/omarchy-adguard.git
```

Accept the prompt to enable it, or enable it yourself and put it next to the
network icon:

```bash
omarchy plugin enable ram.adguard --section right --before omarchy.network
```

## Update

```bash
omarchy plugin update ram.adguard
```

## Removing

```bash
omarchy plugin remove ram.adguard
```

That removes the widget and everything it installed, which is only its own
directory. The plugin writes no files, so nothing of its own survives. The
systemd unit at `~/.config/systemd/user/adguard-cli.service` is yours, created
by you in the step above, and stays as it is; run
`systemctl --user disable --now adguard-cli.service` and delete the file if
you no longer want the proxy either. AdGuard CLI itself is untouched.

## Settings

Per-widget settings live on its entry in `~/.config/omarchy/shell.json`:

| Key | Default | Meaning |
|---|---|---|
| `unit` | `adguard-cli.service` | Name of the systemd user unit to control |
| `refreshIntervalSec` | `10` | How often the state is re-read (3–600) |
| `showStats` | `true` | Count blocked requests from AdGuard's access log; `false` skips the counts (the Blocked tab still reads the log when opened) |
| `notify` | `true` | Send a desktop notification when the proxy fails or stops unexpectedly |

```json
{ "id": "ram.adguard", "unit": "adguard-cli.service", "refreshIntervalSec": 10 }
```

## Keybinds and scripts

The plugin answers on the `ram.adguard` IPC target:

```
omarchy-shell ram.adguard toggle         # open or close the panel
omarchy-shell ram.adguard toggleService  # start or stop the proxy
omarchy-shell ram.adguard start
omarchy-shell ram.adguard stop
omarchy-shell ram.adguard enableBoot
omarchy-shell ram.adguard disableBoot    # keep running now, skip next boot
omarchy-shell ram.adguard toggleDns      # DNS filtering; also enableDns, disableDns
omarchy-shell ram.adguard version        # "1.5.0 (1.5.1 available)"
omarchy-shell ram.adguard update         # open the update terminal, if there is an update
omarchy-shell ram.adguard refresh
omarchy-shell ram.adguard status         # "Blocking ads", "Proxy stopped", ...
omarchy-shell ram.adguard showPage blocked      # open on a tab: overview, blocked, filters
omarchy-shell ram.adguard allow example.com     # allow a domain; unallow switches the rule off again
omarchy-shell ram.adguard disableFilter 233     # switch a filter list off; enableFilter for on
omarchy-shell ram.adguard checkUpdates   # have AdGuard fetch newer filter lists
omarchy-shell ram.adguard filters        # {"enabled":12,"newest":"…","lists":[{"id":2,"on":true,"title":"…"},…]}
omarchy-shell ram.adguard stats          # {"since":"2026-04-20","ads":…,"trackers":…,"threats":…,"today":{…}}
```

For example, in `~/.config/hypr/bindings.lua`:

```
bind = SUPER SHIFT, G, exec, omarchy-shell ram.adguard toggleService
```

## What it does on your system

- **Commands it runs**, all by fixed path under `/usr/bin` and as argv arrays:
  `systemctl --user is-active | is-enabled | start | stop | restart | enable |
  disable -- <unit>`, and `adguard-cli status`, `adguard-cli filters list`,
  `adguard-cli filters list --all` and `adguard-cli --version` (all
  read-only), `adguard-cli config set dns_filtering.enabled true | false` when
  you throw the DNS filtering switch, `adguard-cli filters enable | disable
  <id>` when you throw a filter list's switch, and `adguard-cli check-update`
  when you press Check. `/usr/bin/notify-send` is run for the two
  notifications. Inside
  `bin/adguard-state` the output of each is capped (8 KiB; 256 KiB for the filter listing), given a 10 s
  deadline through `timeout`, filtered by `sed`, `grep` and `awk`, and turned
  into one JSON line with `jq`. The shell side caps the helper's output again.
- **Deadlines**: the shell starts every helper and command under
  `/usr/bin/timeout -k 2`, which puts it in a process group of its own and
  stops that whole group, pipelines included, at the deadline (25 s for the
  state helper, 12 s for the Blocked tab, 85 s for the actions you start,
  since Check downloads data) or when the shell signals it. Timers in the
  shell are a second, later bound.
- **Blocked tab**: while it is showing, `bin/adguard-blocked` reads today's
  access log lines and AdGuard's user rules and prints the eight most blocked
  host names and the allowed ones. The scan is bounded: each log is opened
  once, measured through that open handle, and exactly that many bytes are
  read from the same handle, so a log that grows or is replaced meanwhile adds
  nothing; at most 32 MiB in all, newest files first, at most 4096 distinct
  hosts counted, the eight picked in one pass without sorting, and the whole
  script under its own 10 s `timeout`. Allow and Remove run
  `bin/adguard-rules`, which accepts only a plain host name, keeps every other
  line byte for byte, and runs `systemctl --user try-restart -- <unit>`. It
  edits `user.txt` in place and never replaces it with a new file, so the
  file's owner, group, mode, ACL, extended attributes and hard links stay as
  they were. It works from inside AdGuard's data directory, refuses a
  `user.txt` that is a symbolic link, opens the file once, and reads and
  writes only through that open handle. Nothing in the file is truncated,
  moved or rewritten: a rule is switched on or off by writing its first
  character (`@` or `!`), and a new rule is appended as a comment and then
  switched on. Stopped at any point, even by a deadline, the file holds whole
  rules only, and running the same command again finishes the job. A
  `user.txt` that does not exist yet is created with `O_EXCL` and the mode
  your umask gives. Success means that `user.txt` is still the file that was
  checked or written and that a running proxy was restarted after that; the
  restart happens even when the file already was as asked, so repeating a
  command whose restart failed brings the running proxy in line. If the file
  changes while it is being edited, it is left alone and you are asked to try
  again.
- **Updating AdGuard CLI**: only when you press Update. The shell starts
  `/usr/bin/omarchy-launch-floating-terminal-with-presentation` with
  `bin/adguard-update`, which runs `systemctl --user stop`, `adguard-cli update
  --verbose` and `systemctl --user start` in that terminal. The download and
  installation are AdGuard's own updater; if it asks for a password, it asks
  you, in the terminal.
- **Inputs it trusts**: the `unit` setting is accepted only when it is a plain
  unit name ending in `.service`; otherwise the default is used. Every value
  read back from systemd or AdGuard is matched against a short allowlist or an
  address pattern before it is shown, and every text in the panel renders as
  plain text.
- **Privileges**: none beyond your own user. No sudo or pkexec is required;
  `systemctl` is only ever called with `--user`.
- **Files**: the only file it writes is AdGuard's user rules,
  `~/.local/share/adguard-cli/user.txt`, and only when you press Allow or
  Remove. The DNS filtering and filter list switches have AdGuard CLI change
  its own config, `~/.local/share/adguard-cli/proxy.yaml`. It reads
  `~/.local/share/adguard-cli/logs/access.log*` to count blocked requests,
  unless `showStats` is off. That log lists the hosts your apps contact; only
  the counts leave that helper, the Blocked tab shows the most blocked host
  names on screen while it is open, and how far the log was read is kept in
  the shell's memory, not on disk.
- **Network**: none of its own. AdGuard's proxy is AdGuard's business, and
  so are its update check, the filter data it downloads when you press Check,
  and the download when you update.
- **Background**: nothing. The state is polled from a timer in the shell, one
  short-lived helper at a time.

## Security

This plugin runs unsandboxed inside `omarchy-shell` when enabled. Review its
source and the behaviour above before installing it.

## Validate from source

```bash
omarchy plugin validate .
```

## License

[MIT](LICENSE)
