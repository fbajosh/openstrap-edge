# Galaxy Ring capability check

This optional Mac tool checks whether a nearby Galaxy Ring exposes a standard Bluetooth heart-rate stream. Edge already has a standard HRS workout accessory adapter. A successful Mac test warrants trying the same device from the iPhone. It cannot establish that iOS or historical sync will work.

## Keep the S24 pairing

1. Sync the ring in Samsung Health on the S24. Make sure no other Galaxy Ring is nearby. Leave the WHOOP 4.0 connected to Edge as the primary source. Do not reset or forget either device.
2. From this folder, use Python 3.10 or newer. Allow Bluetooth access to your terminal when prompted.

```sh
python3 -m venv .venv
.venv/bin/python -m pip install 'bleak>=1,<3'
.venv/bin/python probe.py --seconds 60
```

3. Run first with the S24 connected. If inconclusive, switch Bluetooth off temporarily on the S24, wake the ring near its case, and retry. Decline any new pairing request if you want to preserve the existing setup. Restore S24 Bluetooth afterward and verify sync.
4. If notifications work, repeat for 600 seconds during a WHOOP-recorded session. Compare recording windows and gaps against Samsung Health after sync. The report intentionally excludes HR values. Check that Samsung Health identifies the Ring as the source if a watch is also connected.

Only a single advertisement named Galaxy Ring (including names with suffixes) qualifies. The name is a hint, not proof of identity. The tool lists service UUIDs, checks the standard battery characteristic and subscribes only to standard heart-rate notifications. No vendor commands, identifiers, raw payloads or health records are saved. Subscription changes the Bluetooth notification setting for the session.

| Result | Meaning |
|---|---|
| No unique matching advertisement | Inconclusive. A paired ring may be silent or omit its name. |
| No heart_rate_notify | Standard live HR was unavailable on this connection. |
| Zero valid notifications | The characteristic exists but no usable measurement arrived. |
| Valid notifications | Try Edge’s standard HR sensor pairing during a workout. Verify the device identity, since WHOOP can also advertise HR. |

Keep WHOOP as the daily source. No Ring records are imported by this tool. Local parser and mocked connection tests run with `python3 -m unittest discover -s tool/galaxy_ring` from the repository root.
