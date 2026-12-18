"""Create or remove a temporary HA guest user. Runs inside the HA container.

Not deployed by Ansible: a one-off for a house guest. Copy it in, run, remove:
    scp guest_user.py dockassist:homeassistant/

    docker exec home-assistant python /config/guest_user.py create
    docker exec home-assistant python /config/guest_user.py remove
    docker exec home-assistant python /config/guest_user.py show

create: non-admin (system-users), local_only, username "guest", random password
printed once. remove: deactivates then deletes the user (drops every refresh
token) and lists mobile_app entries so the guest phone's can be deleted.
"""
import asyncio
import json
import re
import secrets
import sys

import aiohttp

NAME, USERNAME = "Guest", "guest"
URL = "ws://127.0.0.1:8123/api/websocket"


def token():
    txt = open("/config/secrets.yaml").read()
    return re.search(r'^ha_monitor_token:\s*"?([^"\s]+)', txt, re.M).group(1)


async def main(cmd):
    async with aiohttp.ClientSession() as s, s.ws_connect(URL) as ws:
        await ws.receive_json()
        await ws.send_json({"type": "auth", "access_token": token()})
        assert (await ws.receive_json())["type"] == "auth_ok"
        n = 0

        async def call(**msg):
            nonlocal n
            n += 1
            await ws.send_json({"id": n, **msg})
            while True:
                r = await ws.receive_json()
                if r.get("id") == n:
                    if not r.get("success"):
                        sys.exit(f"FAILED {msg['type']}: {r.get('error')}")
                    return r.get("result")

        users = await call(type="config/auth/list")
        guest = [u for u in users if u["name"] == NAME]
        view = lambda u: {k: u.get(k) for k in
                          ("name", "username", "is_active", "is_admin",
                           "local_only", "group_ids", "system_generated")}

        if cmd == "show":
            for u in guest:
                print(json.dumps(view(u)))
            print("no guest user" if not guest else "")
        elif cmd == "create":
            if guest:
                sys.exit("a Guest user already exists; run remove first")
            u = (await call(type="config/auth/create", name=NAME,
                            group_ids=["system-users"], local_only=True))["user"]
            pw = "-".join(secrets.token_urlsafe(4) for _ in range(4))
            await call(type="config/auth_provider/homeassistant/create",
                       user_id=u["id"], username=USERNAME, password=pw)
            u = [x for x in await call(type="config/auth/list")
                 if x["id"] == u["id"]][0]
            print(json.dumps(view(u)))
            print(f"USERNAME={USERNAME}")
            print(f"PASSWORD={pw}")
        elif cmd == "remove":
            for u in guest:
                await call(type="config/auth/update", user_id=u["id"],
                           is_active=False)
                await call(type="config/auth/delete", user_id=u["id"])
                print("deleted user", u["id"])
            entries = await call(type="config_entries/get", domain="mobile_app")
            for e in entries:
                print("mobile_app entry:", e["entry_id"], e["title"])
        else:
            sys.exit(__doc__)


asyncio.run(main(sys.argv[1] if len(sys.argv) > 1 else ""))
