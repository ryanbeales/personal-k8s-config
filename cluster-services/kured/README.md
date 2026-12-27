# kured (Kubernetes Reboot Daemon)

Coordinates safe, one-at-a-time node reboots across the bare-metal Ubuntu hosts (`crobasaurusrex`, `crobceratops`, `croblodocus`) when `unattended-upgrades` writes `/var/run/reboot-required`.

## How It Works

- Runs as a DaemonSet in the `kured` namespace on all Linux nodes **except `crobputer`** (WSL2 cannot reboot itself cleanly from inside Linux, and its kernel is updated via Windows/WSL).
- Checks `/var/run/reboot-required` on each node and only reboots inside the **04:00–05:00 `America/Vancouver`** maintenance window.
- Acquires a cluster-wide lock (`concurrency: 1`, `lockTtl: 30m`) so only one node cordons, drains (30s grace period, 3m timeout, `forceReboot: true`), reboots, and uncordons at a time.
- Exposes Prometheus metrics via a `ServiceMonitor`.

## Host Setup (`unattended-upgrades`)

On each bare-metal Ubuntu host (`crobasaurusrex`, `crobceratops`, `croblodocus`), verify `unattended-upgrades` is enabled and **automatic host reboots are disabled** so `kured` controls the reboot order:

```bash
sudo apt-get update && sudo apt-get install -y unattended-upgrades
sudo dpkg-reconfigure -plow unattended-upgrades
```

In `/etc/apt/apt.conf.d/50unattended-upgrades`, make sure:
- Security (and optionally `-updates`) origins are enabled.
- `Unattended-Upgrade::Automatic-Reboot "false";` (the Ubuntu default — lets `kured` handle reboots safely).

Also configure a headless GRUB timeout drop-in so automated 4 AM reboots never stall on `recordfail`:
```bash
sudo mkdir -p /etc/default/grub.d && printf 'GRUB_TIMEOUT=5\nGRUB_RECORDFAIL_TIMEOUT=5\n' | sudo tee /etc/default/grub.d/99-headless-timeout.cfg && sudo update-grub
```

## Major Ubuntu Release Upgrades

`unattended-upgrades` + `kured` handles regular security, kernel, and package patches within an Ubuntu LTS release (all three bare-metal nodes currently run Ubuntu 26.04 LTS). Major LTS-to-LTS upgrades (beyond Ubuntu 26.04) should still be performed manually per host with `do-release-upgrade` due to ZFS, NVIDIA DKMS drivers, and interactive config prompts.
