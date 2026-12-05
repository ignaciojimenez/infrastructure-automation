#!/usr/bin/env python3
"""Idempotently inject an MQTT config entry into Home Assistant's store.

HA removed YAML configuration of the MQTT broker connection in 2022.9; the
broker/credentials now live only in .storage/core.config_entries as a config
entry. This seeds that entry so the wiring is fully managed by Ansible.

Idempotent: if an mqtt entry already exists it makes no change. A malformed
entry cannot block HA boot — MQTT would simply report "failed to connect".

Inputs (environment, so credentials never reach argv or task logs):
  HA_STORAGE     path to core.config_entries
  MQTT_USERNAME  broker username
  MQTT_PASSWORD  broker password
  MQTT_PORT      broker port (default 1883)

Prints CHANGED or UNCHANGED for the caller's changed_when.

Before a change it saves the store's original bytes beside it as
core.config_entries.pre-mqtt.bak, the rollback point. An UNCHANGED run never
touches the backup, so it keeps the state from before the entry was added.
"""
import json
import os
import sys
import tempfile
import uuid
from datetime import datetime, timezone


def write_atomically(dest, data, like):
    """Replace dest with data via a temp file and rename in dest's directory.

    The temp file takes the owner and mode of `like` (an os.stat result), so
    the result matches the store HA wrote, whoever runs this script.
    """
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(dest), prefix=".inject-mqtt.")
    try:
        os.fchown(fd, like.st_uid, like.st_gid)
        os.fchmod(fd, like.st_mode & 0o7777)
        with os.fdopen(fd, "wb") as fh:
            fh.write(data)
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp, dest)
    except BaseException:
        if os.path.exists(tmp):
            os.unlink(tmp)
        raise

path = os.environ["HA_STORAGE"]
username = os.environ["MQTT_USERNAME"]
password = os.environ["MQTT_PASSWORD"]
port = int(os.environ.get("MQTT_PORT", "1883"))

with open(path, "rb") as fh:
    original = fh.read()
    st = os.fstat(fh.fileno())
store = json.loads(original)

entries = store["data"]["entries"]
if any(e.get("domain") == "mqtt" for e in entries):
    print("UNCHANGED")
    sys.exit(0)

now = datetime.now(timezone.utc).isoformat()
entries.append(
    {
        "created_at": now,
        "modified_at": now,
        "data": {
            "broker": "localhost",
            "port": port,
            "username": username,
            "password": password,
        },
        "disabled_by": None,
        "discovery_keys": {},
        "domain": "mqtt",
        "entry_id": uuid.uuid4().hex,
        "minor_version": 1,
        "options": {"discovery": True, "discovery_prefix": "homeassistant"},
        "pref_disable_new_entities": False,
        "pref_disable_polling": False,
        "source": "user",
        "subentries": [],
        "title": "localhost",
        "unique_id": None,
        "version": 2,
    }
)

# The backup is the bytes read above, not the modified store: written after the
# append, it held the mqtt entry too and could not roll anything back. Both
# writes are atomic, so a crash leaves each file either old or new, never torn.
write_atomically(path + ".pre-mqtt.bak", original, st)
write_atomically(path, json.dumps(store, indent=2).encode("utf-8"), st)
print("CHANGED")
