# SPDX-License-Identifier: AGPL-3.0-only
"""Two mutually exclusive sources. Neither starts or owns a BLE connection."""
import json
from gi.repository import Gio, GLib
from omarchy_veazy.protocol import CONTROL_UUID, SERVICE_UUID, Command, decode
from omarchy_veazy.transport import is_veazy_name

DEVICE = 'org.bluez.Device1'
CHAR = 'org.bluez.GattCharacteristic1'
SERVICE = 'org.bluez.GattService1'
BRIDGE = ('org.gnome.Shell', '/io/github/xenophon81/Veazy', 'io.github.xenophon81.Veazy1')


def parse_status(raw):
    """Validate the limited Veazy1.Status payload before updating any widgets."""
    if not isinstance(raw, str) or len(raw) > 4096:
        raise ValueError('Invalid status length')
    data = json.loads(raw)
    if data == {}:
        return data
    if not isinstance(data, dict) or not isinstance(data.get('token'), str) or '\x00' in data['token']:
        raise ValueError('Invalid status envelope')
    for key, low, high in [('target_temperature_c', 40, 210), ('current_temperature_c', 0, 300),
                           ('boost_offset_c', 1, 99), ('superboost_offset_c', 1, 99),
                           ('battery_percent', 0, 100), ('heater_mode', 0, 3)]:
        if key not in data:
            raise ValueError(f'Missing status field: {key}')
        value = data[key]
        if value is None:
            continue
        types = (int, float) if key.endswith('_temperature_c') else (int,)
        if type(value) not in types or not low <= value <= high:
            raise ValueError(f'Invalid status field: {key}')
    for key in ('charging', 'setpoint_reached'):
        if key not in data or (data[key] is not None and type(data[key]) is not bool):
            raise ValueError(f'Invalid status flag: {key}')
    return data


def select(objects):
    devices = [p for p, obj in objects.items() if obj.get(DEVICE, {}).get('Connected')
               and is_veazy_name(obj[DEVICE].get('Name'))]
    if len(devices) != 1:
        return None
    services = [p for p, obj in objects.items() if obj.get(SERVICE, {}).get('Device') == devices[0]
                and obj[SERVICE].get('UUID', '').lower() == SERVICE_UUID]
    paths = [p for p, obj in objects.items() if obj.get(CHAR, {}).get('Service') in services
             and obj[CHAR].get('UUID', '').lower() == CONTROL_UUID and obj[CHAR].get('Notifying')]
    return (devices[0], paths[0]) if len(paths) == 1 else None


class Link:
    def __init__(self, passive, update):
        self.update = update
        self.cancel = Gio.Cancellable()
        self.passive = passive
        self.bus = Gio.bus_get_sync(Gio.BusType.SYSTEM if passive else Gio.BusType.SESSION)
        self.paths = None
        self.signals = []
        self.pending = False
        if passive:
            for interface, member in [('org.freedesktop.DBus.Properties', 'PropertiesChanged'),
                                      ('org.freedesktop.DBus.ObjectManager', 'InterfacesRemoved')]:
                self.signals.append(self.bus.signal_subscribe('org.bluez', interface, member,
                                    None, None, Gio.DBusSignalFlags.NONE, self.signal))
        self.poll()
        self.timer = GLib.timeout_add(1500 if passive else 500, self.poll)

    def signal(self, bus, sender, path, interface, member, params):
        if not self.paths or self.cancel.is_cancelled():
            return
        if member == 'InterfacesRemoved':
            if params.unpack()[0] in self.paths:
                self.paths = None
                self.update({})
            return
        if path not in self.paths:
            return
        name, props, invalid = params.unpack()
        if (name == DEVICE and not props.get('Connected', True)) or (
                name == CHAR and not props.get('Notifying', True)) or set(invalid) & {'Connected', 'Notifying'}:
            self.paths = None
            self.update({})
        elif path == self.paths[1] and name == CHAR and 'Value' in props:
            frame = decode(bytes(props['Value']))
            if frame and frame[0] == Command.STATUS:
                self.update(frame[1])

    def poll(self):
        if self.pending:
            return True
        self.pending = True
        if self.passive:
            args = ('org.bluez', '/', 'org.freedesktop.DBus.ObjectManager', 'GetManagedObjects')
        else:
            args = (*BRIDGE, 'Status')
        self.bus.call(*args, None, None, Gio.DBusCallFlags.NO_AUTO_START, 1200,
                      self.cancel, self.received)
        return True

    def received(self, bus, result):
        self.pending = False
        if self.cancel.is_cancelled():
            return
        try:
            data, = bus.call_finish(result).unpack()
            if self.passive:
                paths = select(data)
                if self.paths != paths:
                    self.update({})
                self.paths = paths
            else:
                self.update(parse_status(data))
        except (GLib.Error, ValueError, TypeError, RecursionError):
            self.paths = None
            self.update({})

    def propose(self, token, kind, value, done):
        if self.passive or self.cancel.is_cancelled() or not token:
            return
        def reply(bus, result):
            if self.cancel.is_cancelled():
                return
            try:
                done(bus.call_finish(result).unpack()[0])
            except GLib.Error:
                done(False)
        self.bus.call(*BRIDGE, 'Propose', GLib.Variant('(ssi)', (token, kind, value)),
                      GLib.VariantType.new('(b)'), Gio.DBusCallFlags.NO_AUTO_START,
                      1500, self.cancel, reply)

    def stop(self):
        self.cancel.cancel()
        GLib.source_remove(self.timer)
        for signal in self.signals:
            self.bus.signal_unsubscribe(signal)
