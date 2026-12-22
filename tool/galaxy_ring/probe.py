"""Local BLE capability check. No device identifiers or HR values in output."""
import argparse
import asyncio
import json
import statistics
import time
from uuid import UUID


def sig(short):
    return f"0000{short}-0000-1000-8000-00805f9b34fb"


def measurement(data):
    """SIG Heart Rate Measurement flags, including optional energy and RR."""
    if not data:
        return None
    flags = data[0]
    end = 3 if flags & 1 else 2
    required = end + (2 if flags & 8 else 0)
    if len(data) < required or flags & 0xE0:
        return None
    tail = len(data) - required
    if flags & 16:
        if tail < 2 or tail % 2:
            return None
    elif tail:
        return None
    if flags & 4 and not flags & 2:
        return None  # contact supported but absent
    return int.from_bytes(data[1:end], 'little') or None


def summary(times):
    gaps = sorted(b - a for a, b in zip(times, times[1:]))
    return {
        'valid_notifications': len(times),
        'first_seconds': round(times[0], 3) if times else None,
        'median_interval': round(statistics.median(gaps), 3) if gaps else None,
        'max_interval': round(max(gaps), 3) if gaps else None,
    }


async def inspect(client, seconds):
    services = client.services
    report = {'services': sorted(str(UUID(s.uuid)) for s in services)}
    battery = services.get_service(sig('180f'))
    hr = services.get_service(sig('180d'))
    report['battery_characteristic'] = bool(battery and battery.get_characteristic(sig('2a19')))
    char = hr.get_characteristic(sig('2a37')) if hr else None
    report['heart_rate_notify'] = bool(char and 'notify' in char.properties)
    if not report['heart_rate_notify']:
        return report
    times = []
    start = time.monotonic()

    def receive(_, data):
        if measurement(data) is not None:
            times.append(time.monotonic() - start)

    try:
        await client.start_notify(char, receive)
        await asyncio.sleep(seconds)
        report['connected_at_end'] = client.is_connected
        if client.is_connected:
            await client.stop_notify(char)
    except Exception as error:
        report['notification_error'] = type(error).__name__
    return {**report, **summary(times)}


async def run(seconds):
    from bleak import BleakClient, BleakScanner
    found = await BleakScanner.discover(timeout=15, return_adv=True)
    candidates = []
    for device, adv in found.values():
        name = adv.local_name or device.name or ''
        if 'galaxy ring' in name.casefold():
            candidates.append(device)
    if len(candidates) != 1:
        return {'matching_advertisements': len(candidates),
                'result': 'Inconclusive. Need exactly one named Galaxy Ring nearby.'}
    if input('Confirm this is your Galaxy Ring. Type RING to connect: ') != 'RING':
        return {'result': 'Cancelled'}
    async with BleakClient(candidates[0], timeout=20) as client:
        return await inspect(client, seconds)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--seconds', type=int, default=60, choices=range(1, 601),
                        metavar='1-600')
    args = parser.parse_args()
    try:
        print(json.dumps(asyncio.run(run(args.seconds)), indent=2))
    except ImportError:
        parser.error('Install bleak in a virtual environment first.')
    except Exception as error:
        parser.exit(1, f'BLE check incomplete ({type(error).__name__}). Check Bluetooth permission and availability.\n')
