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

## Safety

- Algo Trading is turned **on** for books with a saved login.
- Logins are stored as plain text in `~/.config/mt5-systemd`. Only you can read them.
- The bridge has **no password**. Any program on the machine can send orders through it.
- `show` opens a local VNC port without a password while you are viewing.

## Uninstall

```bash
./uninstall.sh
```

Add `--purge` to also delete MT5, the Wine folder and saved logins.

## License

This project is licensed under the MIT License. See the [LICENSE](LICENSE) file for details.

## Acknowledgments

- [WineHQ](https://www.winehq.org) for Wine.
- [MetaQuotes](https://www.metaquotes.net) for MetaTrader 5.
- [systemd](https://systemd.io) for keeping it running.
