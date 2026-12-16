// SPDX-License-Identifier: AGPL-3.0-only
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import {targetAllowed} from './model.js';

const xml = `<node><interface name="io.github.xenophon81.Veazy1">
<method name="Status"><arg type="s" direction="out"/></method>
<method name="Propose"><arg type="s" direction="in"/><arg type="s" direction="in"/>
<arg type="i" direction="in"/><arg type="b" direction="out"/></method>
</interface></node>`;

// A session-bus caller is untrusted. Only a separate local button press can commit.
export class DesktopBridge {
    constructor(client, display, menuOpen = () => false) {
        this.client = client;
        this.menuOpen = menuOpen;
        this.display = display;
        this.token = GLib.uuid_string_random();
        this.api = Gio.DBusExportedObject.wrapJSObject(xml, this);
        this.api.export(Gio.DBus.session, '/io/github/xenophon81/Veazy');
    }
    sync() {
        const c = this.client;
        const s = c.snapshot;
        const key = c.mode === 'live' && c.canControl ?
            JSON.stringify([s.target_temperature_c, s.boost_offset_c, s.superboost_offset_c, s.heater_mode]) : '';
        if (key !== this.key) {
            this.key = key;
            this.clear();
        }
    }
    Status() {
        this.sync();
        if (!this.key) return '{}';
        const {target_temperature_c, boost_offset_c, superboost_offset_c, battery_percent,
            current_temperature_c, charging, heater_mode, setpoint_reached} = this.client.snapshot;
        return JSON.stringify({target_temperature_c, boost_offset_c, superboost_offset_c,
            battery_percent, current_temperature_c, charging, heater_mode, setpoint_reached,
            token: this.request ? '' : this.token});
    }
    Propose(token, kind, value) {
        this.sync();
        if (this.menuOpen() || !this.key || this.request || token !== this.token || !Number.isInteger(value)) return false;
        const s = this.client.snapshot;
        if (kind !== 'target' && kind !== 'mode') return false;
        const mode = kind === 'mode' ? value : s.heater_mode;
        const base = kind === 'target' ? value : s.target_temperature_c;
        if (!(kind === 'mode' && mode === 0) &&
            (!Number.isInteger(s.heater_mode) || !targetAllowed(base, s.boost_offset_c, s.superboost_offset_c, mode)))
            return false;
        const offset = mode === 2 ? s.boost_offset_c : mode === 3 ? s.superboost_offset_c : 0;
        this.request = {kind, value, mode, effective: base + offset, deadline: GLib.get_monotonic_time() + 20000000};
        this.timer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 20000, () => {
            this.timer = 0;
            this.clear();
            return GLib.SOURCE_REMOVE;
        });
        this.display(this.request);
        return true;
    }
    confirm() {
        this.sync();
        const r = this.request;
        this.clear();
        if (!r || GLib.get_monotonic_time() >= r.deadline) return false;
        return r.kind === 'target' ? this.client.setTarget(r.value) : this.client.setHeaterMode(r.value);
    }
    clear() {
        if (this.timer) GLib.Source.remove(this.timer);
        this.timer = 0;
        this.request = null;
        this.token = GLib.uuid_string_random();
        this.display(null);
    }
    destroy() {
        this.api.unexport();
        this.clear();
    }
}
