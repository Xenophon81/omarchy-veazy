// SPDX-License-Identifier: AGPL-3.0-only
// Run only with dbus-run-session.
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import {DesktopBridge} from '../../platforms/gnome/desktop.js';
const writes = [];
const c = {mode: 'live', canControl: true, snapshot: {target_temperature_c: 180,
    boost_offset_c: 15, superboost_offset_c: 25, heater_mode: 0},
    setTarget: v => writes.push(v), setHeaterMode: v => writes.push(v)};
const bridge = new DesktopBridge(c, () => {});
function check(test) { if (!test) throw Error('Bridge assertion failed'); }
const bus = Gio.DBus.session;
function call(name, params = null) {
    return new Promise((resolve, reject) => bus.call(bus.get_unique_name(),
        '/io/github/xenophon81/Veazy', 'io.github.xenophon81.Veazy1', name, params,
        null, 0, 1000, null, (conn, res) => {
            try { resolve(conn.call_finish(res).deepUnpack()[0]); } catch (e) { reject(e); }
        }));
}
const token = JSON.parse(await call('Status')).token;
check(await call('Propose', new GLib.Variant('(ssi)', [token, 'mode', 2])));
check(!writes.length && !bridge.Propose(token, 'mode', 3));
check(bridge.confirm() && writes[0] === 2);
check(!bridge.confirm() && !bridge.Propose(token, 'mode', 1));
check(!bridge.Propose(bridge.token, 'target', 220));
check(bridge.Propose(bridge.token, 'target', 170));
c.snapshot.heater_mode = 3;
check(!bridge.confirm() && !bridge.Propose(bridge.token, 'target', 190));
check(bridge.Propose(bridge.token, 'mode', 0));
bridge.request.deadline = 0;
check(!bridge.confirm() && writes.length === 1);
c.canControl = false;
check(bridge.Status() === '{}');
bridge.destroy();
print('BRIDGE_OK');
