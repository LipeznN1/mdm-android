# Android MDM

Centralized, self-hosted management of corporate Android phones. The project is based on [Headwind MDM](https://h-mdm.com) Community and adds a custom web panel and a custom Android agent.

## Features

- QR code enrollment, with the agent as device owner
- Separate configurations per department, each with its own apps and restrictions
- Kiosk mode, with the status bar, notifications and Recents button locked
- Remote app installation and removal
- Remote clearing of app data
- Phone location on a map
- Agent updates from the panel
- Real-time commands over MQTT

## Architecture

```
Browser ──── HTTP 8080 ────┐
                           ├── Tomcat (Headwind MDM + panel) ── PostgreSQL
Phones ───── HTTP 8080 ────┤
       └──── MQTT 31000 ───┘
```

| Component | Technology |
|---|---|
| MDM server | Headwind MDM 5.41.1 Community |
| Application | OpenJDK 17 and Tomcat 9 |
| Database | PostgreSQL |
| Operating system | Ubuntu Server, or Windows 11 with WSL2 |
| Agent | Custom Headwind MDM Launcher 6.40, Android 8.0 or later |

## Panel

Available at `http://SERVER_IP:8080/painel/`, with the same users as Headwind.

| Screen | Purpose |
|---|---|
| Overview | Device summary |
| Devices | List, details and actions for each phone |
| Location | Phone positions on the map |
| Configurations | Apps, restrictions and kiosk for each department |
| Apps | APK catalog and versions |
| Groups | Device organization |
| Users | Panel accounts and roles |
| Enroll phone | QR code generation |

## Agent

App installed on the phone during enrollment. It applies the department configuration, keeps the apps up to date and runs the commands sent by the panel:

| Command | Action |
|---|---|
| `configUpdated` | Syncs the configuration |
| `nardiniLocate` | Requests the location |
| `nardiniInstall` | Installs an app |
| `nardiniWipe` | Restores the phone to factory settings |
| `uninstallApp` | Uninstalls an app |
| `clearAppData` | Clears the data of an app |
| `clearDownloadHistory` | Clears the download history |
| `reboot` | Restarts the phone |
| `exitKiosk` | Leaves kiosk mode |
| `adminPanel` | Opens the administrator screen |

Commands are sent through `POST /rest/plugins/push/private/send`.

## Repository structure

| Directory | Contents |
|---|---|
| `server/` | Installer, systemd services, configuration template and panel |
| `agent/src/` | Java classes added to the agent |
| `agent/theme/` | Custom icons and screens |
| `agent/scripts/` | Base code download, build and QR code generation |
| `windows/` | Server startup on Windows with WSL2 |

## Server requirements

| | Testing | Production |
|---|---|---|
| Memory | 8 GB | 16 GB |
| Disk | 20 GB free | 100 GB free on SSD |
| Network | DHCP | Static IP or DNS name |

Open TCP ports 8080 and 31000 to the network used by the phones.

## Installation

Some files are not versioned and must be added to `server/package/` before installing:

| File | Contents | Required |
|---|---|---|
| `system/ROOT.war` | Headwind MDM 5.41.1 server | Yes |
| `system/ROOT.xml.template` | Server configuration | Yes |
| `system/tomcat.tar.gz` | Tomcat; downloaded from the Apache website if missing | No |
| `database/hmdm.sql.gz` | Database copy | Not with `--no-data` |
| `files/files.tar.gz` | APKs and images | Not with `--no-data` |

Create the configuration file from the example and set `hash.secret` and `mqtt.admin.password`:

```bash
cd server
cp package/system/ROOT.xml.template.example package/system/ROOT.xml.template
nano package/system/ROOT.xml.template
sudo ./install.sh --address SERVER_IP -y
```

The installer fills in the server address and the database password.

| Option | Purpose |
|---|---|
| `--address` | IP or name used by the phones |
| `--port` | Changes the HTTP port |
| `--dynamic-ip` | Updates the address when the IP changes; for testing only |
| `--no-data` | Clean installation, without the database from the package |
| `--replace` | Installs over an existing Headwind |
| `--open-firewall` | Opens the ports in `ufw` |

Verification:

```bash
systemctl is-active postgresql tomcat9
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/painel/
```

The expected result is `active` for both services and HTTP code `200`.

## Enrolling a phone

1. Restore the phone to factory settings.
2. In the panel, open **Enroll phone** and select the department configuration.
3. On the Android welcome screen, tap the same spot repeatedly until the QR code reader opens.
4. Scan the code and connect the phone to the server network.
5. Check that the phone appears under **Devices**.

Each phone must be linked to a single server.

## Building the agent

Requires JDK 17, Gradle 8.13 and the Android SDK (platform 34). Before building, create:

- `/root/nardini-hash.secret`, with the same value as `hash.secret` on the server;
- `/root/nardini-signing.properties`, with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`.

```bash
sudo agent/scripts/01-clone.sh
sudo agent/scripts/03-build.sh -PappId=com.example.mdm -PverCode=15418
```

The source and SDK directories can be changed with the `NARDINI_SRC` and `ANDROID_HOME` variables.

## Publishing a new agent version

1. Build the APK with a `versionCode` higher than the current one and the same signing key.
2. Copy the file to `/var/lib/tomcat9/work/files/`, owned by `tomcat`.
3. Register the new version with the link `http://SERVER_IP:8080/files/FILE.apk`.
4. Select the new version in the department configuration and save.

## Operation

| Task | Command |
|---|---|
| Service status | `systemctl status tomcat9 postgresql` |
| Restart the MDM server | `sudo systemctl restart tomcat9` |
| Follow the logs | `sudo journalctl -u tomcat9 -f` |
| Database backup | `sudo -u postgres pg_dump -Fc hmdm > hmdm.dump` |

Include in the backup the `/var/lib/tomcat9/work/files` directory, where the APKs are stored, and the agent signing key, kept in a safe place.

## Security

- Passwords, signing keys, agent APKs and database copies are not versioned.
- The agent APK contains a secret shared with the server and must only be distributed on the internal network.
- In production, HTTPS and restricting the panel to the administration network are recommended.

## License

The agent is derived from [hmdm-android](https://github.com/h-mdm/hmdm-android), by Headwind Solutions. The original license and notices are in `agent/LICENSE` and `agent/NOTICE`.
