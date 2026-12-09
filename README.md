# README.md v2026.12.06-1

<p align="center">
  <img src="examples/usr/share/myWatchDog/logo/myWatchDog-Logo.jpeg" alt="myWatchDog logo" width="280">
</p>

## myWatchDog – Advanced Linux Service & Process Monitor

myWatchDog is a flexible, script-based system watchdog that automatically monitors **Systemd services**, **processes**, and **any scripts**.

It supports:

- Automatic restarts in case of errors
- Detection of “zombie” and “D-state” processes
- CPU freeze detection (jiffies monitoring)
- Telegram notifications (including daily, weekly, and monthly reports)
- Individual configuration per service/process
- Logging per service

Automatic restarts require a configured restart command and automatic restart to be enabled for the service.

---

## 📦 Installation

### Normal Installation

Installs myWatchDog, configs, and cronjob (if not existing). The installer also copies the logos and DNS check scripts.

```bash
sudo make install
```

## 📦 Force Installation

Replaces existing installed files, including `main.conf` and the cron file. Preserve your local settings before using this mode.

```bash
sudo make install FORCE=1
```

## Dry-Run / Simulation

Shows what would happen without making any changes.

```bash
make install DRY_RUN=1
```

## Dry-Run + Force

Simulates installation and shows what would be overwritten.

```bash
make install DRY_RUN=1 FORCE=1
```

## ✅ Notes:

Default installation paths:

| Path | Contents |
| --- | --- |
| `/usr/local/sbin/` | `myWatchDog.sh` and four `watchdog-dns-*` scripts |
| `/etc/myWatchDog/main.conf` | Global settings, including Telegram and logging |
| `/etc/myWatchDog/services/` | Per-service configuration and installed `.conf.example` templates |
| `/etc/cron.d/mywatchdog` | Default schedule |
| `/usr/share/myWatchDog/` | Telegram report logos |

The default cron entries run daily at **06:00**, on Mondays at **06:01**, and on the first day of the month at **06:02**, using the server's local time. If you already schedule myWatchDog in `/etc/crontab`, keep one active set of entries.

Override `BINDIR` to change the executable directory. The installer renders the resulting main script path into the installed cron file. Adjust paths in service templates and systemd examples before activating them with a custom executable directory.

## 📂 Example Directory Structure After Installation

Run `make show` to inspect the installed files. It uses `tree` if available and falls back to a text listing.

```text
/etc/cron.d/
└── mywatchdog
/etc/myWatchDog/
├── main.conf
└── services/
    ├── process-service.conf.example
    ├── script-service.conf.example
    ├── systemd-service.conf.example
    ├── certtool-summary.conf.example
    ├── dns-authority.conf.example
    ├── dns-jobs.conf.example
    ├── dns-maintenance.conf.example
    ├── dnssec.conf.example
    └── mysql.conf.example
/usr/local/sbin/
├── myWatchDog.sh
├── watchdog-dns-authority
├── watchdog-dns-jobs
├── watchdog-dns-maintenance
└── watchdog-dnssec
/usr/share/myWatchDog/
├── myWatchDog-Daily-Logo.jpeg
├── myWatchDog-Logo.jpeg
├── myWatchDog-Monthly-Logo.jpeg
└── myWatchDog-Weekly-Logo.jpeg
```

## ⚙ Configuration

```text
main.conf – global settings
services/ – individual service/process configuration
# Logs are written per service, configurable in main.conf or per service config.
```

Edit `/etc/myWatchDog/main.conf` and keep Telegram credentials out of version control. To enable a check, copy the relevant `.conf.example` to a file ending in `.conf` in the same directory and adapt it to your system. For example, `dns-jobs.conf` is selected with `--service dns-jobs`.

Script checks should emit a JSON object with either a string-valued `message` or string-valued entries for individual findings. A script can return exit status zero with a completed report that contains warnings or failures. A nonzero exit status is reported as an execution failure.

## 💬 Notifications

Telegram notifications can be configured per service or globally.
Supports daily, weekly, and monthly reports.

Use `--get-chatid` or `-i` to start OTP pairing and obtain a Telegram chat ID. Use `--test-telegram` to test delivery and `--notify PREFIX MESSAGE` to send a direct message. Report modes are `daily`, `weekly`, and `monthly`.

## 🛠 Usage

```text
Usage: /usr/local/sbin/myWatchDog.sh [options]

Options:
  --test, -t              Test mode (no real restarts by default)
  --restart, -r           Force restart in test mode
  --mode, -m MODE          Mode: daily, weekly, monthly
  --get-chatid, -i         Start OTP pairing to get chat id via Telegram
  -h, --help              Show this help
  --dry-run               Run checks without watchdog restarts or Telegram sends
  --service NAME         Select a check by config basename (without .conf)
  --test-telegram         Send a Telegram test message
  --notify PREFIX MESSAGE Send a direct Telegram notification
  --version              Show version information
  --system-info          Show system information, service configs and cron jobs
```

`--restart` can trigger a real restart in test mode when the service allows automatic restarts. Explicit Telegram tests and direct notifications send real messages.

```bash
/usr/local/sbin/myWatchDog.sh --version
/usr/local/sbin/myWatchDog.sh --help
/usr/local/sbin/myWatchDog.sh --system-info
/usr/local/sbin/myWatchDog.sh --dry-run --service dns-jobs -m daily
/usr/local/sbin/myWatchDog.sh --test-telegram -m daily
/usr/local/sbin/myWatchDog.sh -m daily --notify "myWatchDog" "Notification test"
```

`--dry-run` still executes configured check scripts. Telegram sends and watchdog-managed restarts are suppressed. Explicit Telegram tests and direct notifications send real messages.

## DNS monitoring

The DNS checks read host settings from `/etc/myWatchDog/dns.conf`. Copy the supplied `dns.conf.example` to that path and fill in the values for your host before enabling the checks. The file is sourced as Bash. Keep it writable only by the administrator who manages the watchdog. Use `MYWATCHDOG_DNS_CONFIG` to select another trusted configuration file.

- `DOMAINS` lists the zones to check.
- `DNS_LOCAL_SERVER` sets the address of the local authoritative DNS server.
- `DNS_EXCLUDED_NAMESERVERS` is empty by default. List explicitly approved exclusions here. Names are matched case-insensitively with or without a trailing dot.
- `DNS_SERVICES` and `DNS_TIMERS` select the systemd units to inspect.
- `DNS_SIGNED_ZONE_DIR` locates signed zones for the DNSSEC check.
- `HG_DIR`, `DST`, `ZONE_DIR`, `LOCK`, and `DNS_DISK_PATHS` configure the maintenance check. Use the same lock as the local DNS writer.

For an existing setup, copy the local settings into this configuration before updating the DNS executables. You can source a trusted local DNS automation configuration from this file if it already defines the shared paths and zone list.

| Template | Checks |
| --- | --- |
| `dns-jobs.conf.example` | Timer state, next scheduled time, and the last result of `dnssec-resign.service` and `dehydrated.service` |
| `dnssec.conf.example` | Verification and earliest signature expiry of signed zone files, plus the SOA serial served by local BIND |
| `dns-authority.conf.example` | NS records and SOA serials from the configured authoritative nameservers, compared with local BIND. Explicit exclusions are reported. This check covers the local zone's NS list. |
| `dns-maintenance.conf.example` | Mercurial revisions and tracked changes, ACME TXT records in unsigned zone files, and filesystem usage |

The DNSSEC, authority and maintenance checks use BIND utilities such as `dig`, `named-compilezone` and `dnssec-verify`, plus `hg` and `flock` for the maintenance check. The checks report findings without changing zones or restarting BIND.

The separate `certtool-summary.conf.example` requires `certtool-summary` v1.4 at `/usr/local/sbin/certtool-summary`. That tool is installed separately. The `mysql.conf.example` checks the MariaDB process name `mariadbd`. It does not execute a SQL query.

## Immediate systemd failure notifications

The examples under `examples/etc/systemd/system/` add an `OnFailure` handler to `dnssec-resign.service` and `dehydrated.service`. On failure, systemd invokes `dns-watchdog-notify@.service`, which calls myWatchDog to send a Telegram message independently of cron.

To enable this integration, review and copy the template and the two drop-ins into the corresponding locations under `/etc/systemd/system/`, then run `sudo systemctl daemon-reload`. Check the effective configuration with:

```bash
systemctl show dnssec-resign.service dehydrated.service -p Id -p OnFailure
```

## 📝 License

### Licensed under GPL-3.0-or-later

See [LICENSE](LICENSE).
