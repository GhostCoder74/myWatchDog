# myWatchDog v2026.12.06-1

<p align="center">
  <img src="examples/usr/share/myWatchDog/logo/myWatchDog-Logo.jpeg" alt="myWatchDog logo" width="280">
</p>

myWatchDog monitors systemd services, named processes, and external check scripts on Linux. It can log and report findings through Telegram and run a configured restart command when automatic restarts are enabled for a service. Process checks include zombie and uninterruptible sleep detection and CPU-time monitoring.

## Install

The watchdog and its installer use Bash and standard Linux utilities. Use systemd for service checks and failure handlers. Install `jq` for JSON script reports and `curl` for Telegram notifications.

```bash
make install DRY_RUN=1
sudo make install
make show
```

By default, the installer skips existing files. `FORCE=1` replaces existing installed files, including `main.conf` and the cron file. To preview that operation, run `make install DRY_RUN=1 FORCE=1`.

| Path | Contents |
| --- | --- |
| `/usr/local/sbin/` | `myWatchDog.sh` and four `watchdog-dns-*` scripts |
| `/etc/myWatchDog/main.conf` | Global settings, including Telegram and logging |
| `/etc/myWatchDog/services/` | Per-service configuration and installed `.conf.example` templates |
| `/etc/cron.d/mywatchdog` | Default schedule |
| `/usr/share/myWatchDog/` | Telegram report logos |

The default cron entries run daily at **06:00**, on Mondays at **06:01**, and on the first day of the month at **06:02**, using the server's local time. If you already schedule myWatchDog in `/etc/crontab`, keep one active set of entries.

Override `BINDIR` to change the executable directory. The installer renders the resulting main script path into the installed cron file. Adjust paths in service templates and systemd examples before activating them with a custom executable directory.

## Configure and test

Edit `/etc/myWatchDog/main.conf` and keep Telegram credentials out of version control. To enable a check, copy the relevant `.conf.example` to a file ending in `.conf` in the same directory and adapt it to your system. For example, `dns-jobs.conf` is selected with `--service dns-jobs`.

Script checks should emit a JSON object with either a string-valued `message` or string-valued entries for individual findings. A script can return exit status zero with a completed report that contains warnings or failures. A nonzero exit status is reported as an execution failure.

```bash
/usr/local/sbin/myWatchDog.sh --version
/usr/local/sbin/myWatchDog.sh --help
/usr/local/sbin/myWatchDog.sh --system-info
/usr/local/sbin/myWatchDog.sh --dry-run --service dns-jobs -m daily
/usr/local/sbin/myWatchDog.sh --test-telegram -m daily
/usr/local/sbin/myWatchDog.sh -m daily --notify "myWatchDog" "Notification test"
```

`--dry-run` still executes configured check scripts. Telegram sends and watchdog-managed restarts are suppressed. Explicit Telegram tests and direct notifications send real messages. Use `-m daily`, `-m weekly`, or `-m monthly` to select the report mode. Use `--get-chatid` to start Telegram pairing.

## DNS monitoring

The DNS templates come from the BIND, DNSSEC and Dehydrated setup on `vc6-24`. Review the zone list, paths, timer names and excluded nameservers before using them on another host.

| Template | Checks |
| --- | --- |
| `dns-jobs.conf.example` | Timer state, next scheduled time, and the last result of `dnssec-resign.service` and `dehydrated.service` |
| `dnssec.conf.example` | Verification and earliest signature expiry of signed zone files, plus the SOA serial served by local BIND |
| `dns-authority.conf.example` | NS records and SOA serials from the configured authoritative nameservers, compared with local BIND. Explicit exclusions are reported. This check covers the local zone's NS list. |
| `dns-maintenance.conf.example` | Mercurial revisions and tracked changes, ACME TXT records in unsigned zone files, and filesystem usage |

The DNSSEC, authority and maintenance checks source `/usr/local/lib/bind-zone-common.sh` from the external DNS automation. Their checks use BIND utilities such as `dig`, `named-compilezone` and `dnssec-verify`, plus `hg` and `flock` for the maintenance check. The checks report findings without changing zones or restarting BIND.

The separate `certtool-summary.conf.example` requires `certtool-summary` v1.4 at `/usr/local/sbin/certtool-summary`. That tool is installed separately. The `mysql.conf.example` checks the MariaDB process name `mariadbd`. It does not execute a SQL query.

## Immediate systemd failure notifications

The examples under `examples/etc/systemd/system/` add an `OnFailure` handler to `dnssec-resign.service` and `dehydrated.service`. On failure, systemd invokes `dns-watchdog-notify@.service`, which calls myWatchDog to send a Telegram message independently of cron.

To enable this integration, review and copy the template and the two drop-ins into the corresponding locations under `/etc/systemd/system/`, then run `sudo systemctl daemon-reload`. Check the effective configuration with:

```bash
systemctl show dnssec-resign.service dehydrated.service -p Id -p OnFailure
```

## License

[GPL-3.0-or-later](LICENSE)
