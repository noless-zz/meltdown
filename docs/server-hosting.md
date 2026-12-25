# Hosting the dedicated server

The Linux server build runs on any x86_64 host with systemd. The host pulls the latest
`main` build from the public pre-release `main-latest`, so it stores no credentials and
needs no inbound port for that. As installed, the service answers room codes (section 5),
which needs one inbound UDP port the owner opens; hosting a co-op run on the server itself
is started by hand (section 4).

## 1. Create the VM (Google Cloud)

Compute Engine, Create instance:

| Setting | Value |
| --- | --- |
| Machine type | `e2-micro` |
| Boot disk | Debian 13 or Ubuntu 24.04, standard persistent disk, 10 to 30 GB |
| Firewall | leave HTTP and HTTPS unticked |
| Region | see below |

Google's free allowance covers one `e2-micro` only in `us-east1`, `us-central1` or
`us-west1`; check the current terms at <https://cloud.google.com/free>. Any other region
is billed by the hour. The owner's current VM, `meltdown`, is in `me-west1` (Tel Aviv),
chosen for low latency from Israel and therefore billed.

A Google Cloud budget only sends alerts. It does not stop spending.

## 2. Install

Open an SSH session on the VM and run:

```sh
curl -fsSLO https://raw.githubusercontent.com/noless-zz/meltdown/main/tools/install_server.sh
sudo bash install_server.sh
```

The script creates an unprivileged `meltdown` user, puts the binary in `/opt/meltdown/`,
verifies its checksum, and starts the `meltdown-server` service. It also installs a timer
that repeats the check every hour, so each merge to `main` reaches the host within about
an hour with no further action. Running the script again by hand is safe.

## 3. Check it

```sh
systemctl status meltdown-server          # should say "active (running)"
journalctl -u meltdown-server -n 50       # server log
systemctl list-timers meltdown-server-update.timer
journalctl -u meltdown-server-update -n 20
sudo systemctl start meltdown-server-update   # update now instead of waiting
```

The log shows OpenXR loader errors at start. They are expected on a machine with no
headset runtime; the line to look for is `Meltdown: running flat (no OpenXR session)`.

## 4. Host a co-op run

The same binary hosts one level for a team when given `--host` after `--`:

```sh
sudo -u meltdown /opt/meltdown/meltdown-server.x86_64 --headless -- --host --port 24750 --seed 7 --players 2
```

| Option | Meaning | Default |
| --- | --- | --- |
| `--host` | Host a level instead of answering room codes | needed |
| `--port <n>` | UDP port the clients connect to, 1 to 65535 | 24750 |
| `--seed <n>` | The level, as `--seed=<n>` flies it alone | 1 |
| `--players <n>` | Players in the run, 1 to 4; the run starts when all have joined | 2 |

`--port=24750` works as well as `--port 24750`. A wrong or unknown option stops the server
at once with one line saying why, and exit code 1. The log lines start with
`Meltdown server:`: hosting, each player that joins, and how the run ended. The process ends
with exit code 0 when the run is over (escaped or lost) or every player has left. While one
player of several is gone, the run waits for them.

While no player is connected the server checks for one 10 times a second and is otherwise
idle, so it does not keep a small VM such as an e2-micro busy; with a player connected it
polls up to 240 times a second.

The level has what the same seed has when a headset hosts it outside a run: robots drop
components, dropped guns are rolled, trapped miners can be rescued, the alarm rises, and a
lost ship leaves an escape pod to tow to the repair point. Its rules are those of depth 1,
with no shaft's rewards or risks. The server flies this one level, not a run: when it ends
there is no shaft to choose, the process ends, and another level needs a new start with
another `--seed`.

Clients outside the VM reach it only through an open UDP port. On Google Cloud that is a
VPC firewall rule allowing UDP on the port to the VM; opening it is the owner's choice, since
it makes the port reachable from the internet. Nothing in this repository opens it.

## 5. Room codes

The installed service runs `--headless -- --rooms`: a player hosting a run on their headset
registers with it and gets a five-letter code (letters that read alike, such as O and 0, are
left out); the others type the code and are sent to the host (MP-4). A room closes when its
host leaves or closes it, and its code expires after four hours. At most 50 rooms are open
at once; `--max-rooms <n>` (1 to 1000) changes that, and `--port <n>` the port.

**The one owner step: open UDP port 24760 to the VM.** Without it no headset can reach the
room codes. On Google Cloud, in Cloud Shell or with `gcloud` signed in to the project:

```sh
gcloud compute firewall-rules create meltdown-rooms --direction=INGRESS \
  --allow=udp:24760 --target-tags=meltdown-rooms
gcloud compute instances add-tags meltdown --tags=meltdown-rooms --zone=<the VM's zone>
```

This makes UDP 24760 on the VM reachable from the whole internet; the room server answers
only room packets on it. To close it again:
`gcloud compute firewall-rules delete meltdown-rooms`.

A server installed before room codes needs nothing done: the server build started with no
options answers room codes, so its next hourly update makes it the room server. Running
`install_server.sh` again (section 2) only writes `--rooms` into the service. Either way the
log shows `Meltdown server: answering room codes on UDP port 24760, at most 50 rooms`, and a
line for each room opened and closed. The room server checks its socket 20 times a second
and is otherwise idle, so it leaves a small VM such as an e2-micro free.

### Relay

When a joiner cannot reach the host's headset directly (both behind home routers), the game
can ask the room server to relay instead (#2295). Both keep their connection to the room
server on the same UDP port, and it passes their game packets along, so nobody configures a
router and no other port opens. A room relays for at most three joiners, so four players in
all. While anyone is relayed the server checks its socket 240 times a second instead of 20,
so the game keeps its pace; it goes back to 20 when the last relayed joiner leaves.

The relay only passes game packets. A relayed joiner that sends anything else, such as a
room code to look up, loses its seat with no answer. Each connection may push about
160 kbps (a joiner) or 640 kbps (a host) through the relay, a little above the game's own
limits; the rest is dropped, and a connection that keeps going over for five seconds is cut
off. A host cut off this way loses its room.

Relayed games cost the VM outbound traffic. A busy four-player game measured about
0.5 Mbit/s through the relay, roughly 220 MB an hour. Check the cloud provider's free tier
and network pricing before relying on the relay for long sessions; a direct connection uses
none of the VM's traffic.

## Remove

```sh
sudo systemctl disable --now meltdown-server meltdown-server-update.timer
sudo rm -rf /opt/meltdown /var/lib/meltdown /usr/local/sbin/meltdown-server-update \
  /etc/systemd/system/meltdown-server*
sudo systemctl daemon-reload
sudo userdel meltdown
```
