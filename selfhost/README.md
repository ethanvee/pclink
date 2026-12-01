# PcLink servers

PcLink finds and connects computers through an ID/relay server that you provide. It never uses
RustDesk's public servers: until a server is set, it looks for one on the same computer, and the
home screen offers to set one up. There are two ways to get one.

| | Free: host it yourself | Paid: RustDesk Server Pro |
|---|---|---|
| Remote control, file transfer, chat | yes | yes |
| Connections through NAT and firewalls (relay) | yes | yes |
| Accounts and login | no | yes, incl. OIDC/LDAP and 2FA |
| Synced address book, device groups | no | yes |
| Web console, audit logs, policies | no | yes |
| Cost | your own machine or VPS | yearly license from [RustDesk](https://rustdesk.com/pricing) |

PcLink already includes the client side of every feature in the paid column. They appear as soon as
PcLink is pointed at a server that provides them.

## Free: host it from the PcLink app

PcLink for Windows and Linux includes the server programs (hbbs and hbbr from
[rustdesk-server](https://github.com/rustdesk/rustdesk-server) 1.1.16, AGPL-3.0).

1. Open **Settings → Host server** and click **Start server**.
2. Click **Use this server on this computer**.
3. On your other devices, click **Copy settings for other devices** here, then on that device open
   **Settings → Network → ID/Relay Server** and click **Import server config**. Phones can scan the
   QR code instead.

The server keeps running after PcLink closes, until you stop it or restart the computer. Its key,
database and logs are in the folder **Open server folder** shows (`%APPDATA%\PcLink\server` on
Windows, `~/.config/pclink/server` on Linux); back it up to keep the same key. Devices outside your
network need the ports below forwarded to this computer.

## Free: host it yourself on a server

You need a Linux machine that PcLink users can reach: a VPS, or a home PC with port forwarding.

1. Install Docker and Docker Compose.
2. Open these ports in the firewall (and forward them on your router if self-hosting at home):
   - TCP `21115`, `21116`, `21117` (and `21118`, `21119` for web clients)
   - UDP `21116`
3. Copy this folder to the machine and start the server:
   ```sh
   docker compose up -d
   ```
4. Print the server's public key. You give it to PcLink so it only trusts your server:
   ```sh
   cat data/id_ed25519.pub
   ```
5. In PcLink on every computer, open **Settings → Network → ID/Relay Server** and enter:
   - **ID server:** your server's address (domain or IP)
   - **Key:** the contents of `id_ed25519.pub`

   Leave the relay and API server fields empty.

Keep the `data` folder backed up. If the key changes, every PcLink has to be updated.

**Accounts and address book for free:** community projects add an API server and web console on
top of the free server, for example
[rustdesk-api-server-pro](https://github.com/lantongxue/rustdesk-api-server-pro) and
[rustdesk-console](https://hub.docker.com/r/databk/rustdesk-console). They are not made or
supported by RustDesk. Check their maturity and license before relying on one. Enter their
address in the **API server** field.

## Paid: RustDesk Server Pro

1. Buy a license and install the server following
   [RustDesk's Server Pro guide](https://rustdesk.com/docs/en/self-host/rustdesk-server-pro).
2. In PcLink, open **Settings → Network → ID/Relay Server** and enter the ID server, key and
   **API server** (`https://your-server` or `http://your-server:21114`).
3. Sign in under **Settings → Account**.

## Building a server into PcLink

To ship PcLink pre-configured so users don't have to enter anything, set
`RENDEZVOUS_SERVERS` and `RS_PUB_KEY` in `libs/hbb_common/src/config.rs` to your server's address
and key, then rebuild.
