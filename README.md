# mt5-systemd

Want MetaTrader 5 running on Linux without babysitting it? mt5-systemd installs it under Wine, runs it headless and lets systemd keep it alive.

## Problem Solved

Running MetaTrader 5 on Linux by hand is fragile. This tool addresses that by:

- **One install:** sets up Wine, MetaTrader 5 and the services with one script.
- **Staying up:** restarts the terminal when it dies, and starts it again after a reboot.
- **Separate accounts:** gives each account its own MT5 copy, called a book.

## Situations Where This Tool Can Save You

- **Servers:** run MT5 on a machine with no screen.
- **Several accounts:** control each one on its own.
- **Python trading:** reach MT5 from Linux through the bridge.

## Installation and Setup

### Prerequisites

- Ubuntu 24.04
- A user with `sudo` access
- `git`
- A broker account. A demo account is fine.

### Step-by-Step Installation

1. Clone the repository:

```bash
git clone https://github.com/Stevealila/mt5-systemd.git
```

2. Enter the folder:

```bash
cd mt5-systemd
```

3. Run the installer:

```bash
./install.sh
```

4. Add your first account:

```bash
./mt5ctl add demo1
```

It asks for your login, password and server. Leave the login empty to log in by hand.

## Usage

View the MT5 window:

```bash
./mt5ctl show
```

Some new brokers need one manual login. In the MT5 window, use File, then Open an Account.

| Command | What it does |
|---|---|
| `./mt5ctl add <book>` | Add an account and start it |
| `./mt5ctl remove <book>` | Stop an account. Add `--purge` to delete its terminal and login |
| `./mt5ctl start [book]` | Start all books, or one |
| `./mt5ctl stop [book]` | Stop all books, or one |
| `./mt5ctl restart [book]` | Restart all books, or one |
| `./mt5ctl status` | List the services |

Read the logs:

```bash
journalctl --user -u 'mt5-*'
```

## How It Works

```
mt5-xvfb -> mt5-wm
mt5-wineserver -> mt5-terminal@book -> mt5-bridge@book
```

- `mt5-xvfb` is the virtual screen.
- `mt5-wm` manages the windows on it.
- `mt5-wineserver` is shared by every Wine program.
- `mt5-terminal@book` runs MT5.
- `mt5-bridge@book` lets Linux code talk to MT5. Its port is in `books/<book>.env`.

## Configure

The installer takes the latest Wine Staging. This may be a release candidate. To pin a version you have tested:

```bash
WINE_VERSION='<apt version>' ./install.sh
```

If you do not need the bridge, delete the `bridge/` folder before installing.

## Testing

The test installs everything in a throwaway Ubuntu 24.04 virtual machine. It checks that MT5 runs, recovers after a crash and starts again after a reboot. It does not test broker login or trading.

You need virtualization turned on in the BIOS, about 8 GB of RAM and 40 GB of free disk. Set up Incus once:

```bash
sudo apt update
sudo apt install -y incus qemu-system
sudo usermod -aG incus-admin "$USER"
newgrp incus-admin
incus admin init --minimal
```

Run the test:

```bash
./test/vm.sh
```

Delete the virtual machine afterwards:

```bash
incus delete -f mt5-test
```

### Test Problems

| Problem | Cause and fix |
|---|---|
| `Device not found in profile devices` | Incus has no default disk. `vm.sh` adds it. |
| IPv6 `Network is unreachable` | No working IPv6. `vm.sh` makes `apt` in the virtual machine use IPv4. |
| Your computer is online, the virtual machine is not, and `ping 1.1.1.1` shows `ttl=1` | Your network blocks shared connections. If its rules allow it, run `FIX_TTL=1 ./test/vm.sh`. |
| Still no internet in the virtual machine | Check your firewall. Docker's rules are a common cause. |

`FIX_TTL=1` adds a temporary firewall rule on your computer. The test removes it when it ends. A reboot also removes it.

To remove Incus, QEMU and their settings as well, run `./uninstall.sh --test`. Use it only if you did not have them before the test.

## Uninstall

```bash
./uninstall.sh
```

Add `--purge` to also delete MT5, the Wine folder and saved logins.

Use `--test` to undo the test setup only. See [Testing](#testing).

## License

This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.

## Acknowledgments

- [WineHQ](https://www.winehq.org) for Wine.
- [MetaQuotes](https://www.metaquotes.net) for MetaTrader 5.
- [systemd](https://systemd.io) for keeping it running.