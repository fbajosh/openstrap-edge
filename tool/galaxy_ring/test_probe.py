import unittest
from unittest.mock import AsyncMock, Mock

from probe import inspect, measurement, sig, summary


class ProbeTest(unittest.IsolatedAsyncioTestCase):
    def test_layouts(self):
        self.assertEqual(measurement(bytes([0, 77])), 77)
        self.assertEqual(measurement(bytes([1, 2, 1])), 258)
        self.assertEqual(measurement(bytes([30, 88, 0, 0, 10, 3])), 88)
        for data in ([], [1, 88], [0, 0], [4, 80], [16, 88, 1], [8, 75], [0, 70, 1]):
            self.assertIsNone(measurement(bytes(data)))

    def test_timing(self):
        self.assertIsNone(summary([])['first_seconds'])
        self.assertEqual(summary([1, 2, 5])['median_interval'], 2)

    async def test_missing_hr(self):
        client = Mock()
        client.services = Mock()
        client.services.__iter__ = Mock(return_value=iter([]))
        client.services.get_service.return_value = None
        report = await inspect(client, 0)
        self.assertFalse(report['heart_rate_notify'])
        client.start_notify.assert_not_called()

    async def test_notification(self):
        client = Mock(is_connected=True)
        service = Mock(uuid=sig('180d'))
        char = Mock(properties=['notify'])
        service.get_characteristic.return_value = char
        client.services.__iter__ = Mock(return_value=iter([service]))
        client.services.get_service.side_effect = [None, service]
        client.start_notify = AsyncMock(side_effect=lambda c, fn: fn(c, bytes([0, 87])))
        client.stop_notify = AsyncMock()
        report = await inspect(client, 0)
        self.assertEqual(report['valid_notifications'], 1)
        client.stop_notify.assert_awaited_once_with(char)
        client.write_gatt_char.assert_not_called()
