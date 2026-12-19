# Transmission Auto Quit

[![License](https://img.shields.io/github/license/ayonkhan/transmission-auto-quit)](LICENSE)

A small script for [Transmission](https://transmissionbt.com/) on macOS. It pauses each download when it finishes, so it doesn't keep seeding, and quits Transmission once nothing is left to download.

Transmission runs the script by itself every time a download completes, so you don't need to start it yourself.

## Contents

- [How It Works](#how-it-works)
- [Limitations](#limitations)
- [Requirements](#requirements)
- [Install](#install)
- [Change the Wait Time for Stuck Downloads](#change-the-wait-time-for-stuck-downloads)
- [Check on It](#check-on-it)
- [Troubleshooting](#troubleshooting)
- [License](#license)

## How It Works

Each time a download completes, the script:

1. Waits for Transmission to finish verifying the download, if you have that setting on.
2. Pauses every finished download in the list, so it doesn't seed.
3. Checks the rest of the queue every 30 seconds. If no data has come in for 30 minutes, it pauses the downloads that are stuck, so the next one in the queue can start.
4. Quits Transmission once nothing is left to download and everything is paused.

If it can't read the list or pause the downloads, it leaves Transmission open and writes the reason to a log.

## Limitations

- **It pauses everything that's finished.** This includes older torrents in your list that are still seeding, not only the new download.
- **A finished download can seed for a short time.** The script waits a few seconds before pausing it, or longer if Transmission is still verifying data.
- **Stuck downloads are left unfinished.** They're paused, not removed, so you can resume them later. If your internet goes down for longer than the wait time, downloads that were working get paused too. You can [change the wait time](#change-the-wait-time-for-stuck-downloads).
- **It can't help if the first download gets stuck.** Transmission only runs the script after a download completes, so until then, nothing is watching the queue. To let the next download start anyway, turn on **Transfer is stalled when inactive for** in **Settings > Transfers > Management**.
- **It doesn't wait for paused downloads.** If the only unfinished downloads left are paused, Transmission quits. They stay in your list, so you can resume them later.
- **Remote access with a password isn't supported.** The script connects without a login, on Transmission's default port, 9091.

## Requirements

- macOS, with the Transmission app
- `transmission-remote`, which comes with `transmission-cli` from [Homebrew](https://brew.sh/)

## Install

### 1. Install transmission-remote

If you don't have [Homebrew](https://brew.sh/), install it first by following the steps on its site. Then run:

```bash
brew install transmission-cli
```

### 2. Turn On Remote Access

In Transmission, go to **Settings > Remote** and turn on remote access. The script uses it to read the list and pause downloads.

To check that it works, run this with Transmission open:

```bash
transmission-remote -l
```

It prints your list of torrents.

### 3. Add the Script

Clone this repo:

```bash
git clone https://github.com/ayonkhan/transmission-auto-quit.git
```

Create a folder for the script:

```bash
mkdir -p ~/Scripts
```

Copy the script into it:

```bash
cp transmission-auto-quit/quit-transmission-when-done.sh ~/Scripts/
```

### 4. Select It in Transmission

Go to **Settings > Transfers > Management**. Next to **Call script**, turn on **When download completes** and choose the script.

On the same screen, turn on **Transfer is stalled when inactive for** and leave it at 30 minutes. This is optional, but it lets the next download start if the first one gets stuck.

## Change the Wait Time for Stuck Downloads

The script waits 30 minutes before it pauses stuck downloads. To change that, open `~/Scripts/quit-transmission-when-done.sh` and edit this line near the top:

```bash
STUCK_MINUTES=30
```

For example, use `60` to wait an hour, or `0` to never pause stuck downloads.

## Check on It

The script keeps a log of what it did. The log is created the first time the script runs, so you won't have one until a download completes.

To read it:

```bash
cat ~/Library/Logs/quit-transmission-when-done.log
```

## Troubleshooting

**There's no log.** The script hasn't run yet, because it only runs after a download completes. If one already has, check that the script is selected in Transmission. If it is, the script may not be executable, which can happen if you downloaded it without cloning the repo. To fix that:

```bash
chmod +x ~/Scripts/quit-transmission-when-done.sh
```

**The log says it could not read the torrent list.** The line above that one in the log gives the reason. Check that remote access is on, uses port 9091 and doesn't need a password.

**Transmission doesn't quit.** Something is probably still left to download. The log says how many. If one is stuck, the script pauses it after 30 minutes, unless you changed the wait time. If the log shows an error instead, that's the reason.

## License

[BSD 2-Clause](LICENSE)

This is an unofficial script, and isn't affiliated with the Transmission project.
