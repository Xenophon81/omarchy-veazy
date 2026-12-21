// SPDX-License-Identifier: AGPL-3.0-only
// Loaded only in a private GNOME session by scripts/check-gnome-shell.
import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Meta from 'gi://Meta';
import Shell from 'gi://Shell';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';

function pause(ms) { return new Promise(resolve => GLib.timeout_add(GLib.PRIORITY_DEFAULT, ms, () => { resolve(); return GLib.SOURCE_REMOVE; })); }
let count = 0;
function check(name, condition) { if (!condition) throw Error(name); count++; console.log(`VEAZY_SHELL_PASS ${name}`); }
async function screenshot(name) {
    const capture = GLib.getenv('VEAZY_TEST_CAPTURE');
    if (!capture) return;
    const path = `${GLib.getenv('VEAZY_TEST_OUTPUT')}/${name}`;
    if (capture === 'x11') {
        // Shell.Screenshot can hang under nested X11. DISPLAY is the private server.
        const shot = Gio.Subprocess.new(['xwd', '-root', '-silent', '-out', path + '.xwd'], 0);
        await shot.wait_check_async(null);
        return;
    }
    const stream = Gio.File.new_for_path(path + '.png').replace(null, false, Gio.FileCreateFlags.NONE, null);
    const shooter = new Shell.Screenshot();
    await new Promise((resolve, reject) => shooter.screenshot(false, stream, (obj, result) => {
        try { obj.screenshot_finish(result); resolve(); } catch (error) { reject(error); }
    }));
    stream.close(null);
}
function layout(indicator, name) {
    const monitor = Main.layoutManager.primaryMonitor;
    const work = Main.layoutManager.getWorkAreaForMonitor(monitor.index);
    const menu = indicator.menu.actor;
    const [x, y] = menu.get_transformed_position();
    const scroll = indicator._scroll;
    const child = scroll.get_child();
    const v = scroll.vadjustment;
    const h = scroll.hadjustment;
    const [minimum, natural] = child.get_preferred_height(child.width);
    const overflow = v.upper - v.lower > v.page_size;
    console.log('VEAZY_LAYOUT ' + JSON.stringify({name, work: [work.width, work.height],
        menu: [x, y, menu.width, menu.height], viewport: [scroll.width, scroll.height],
        minimum, natural, vertical: [v.upper, v.page_size, v.value], horizontal: [h.upper, h.page_size]}));
    check(`${name} fits work area`, x >= work.x && y >= work.y &&
        x + menu.width <= work.x + work.width && y + menu.height <= work.y + work.height);
    check(`${name} has no horizontal overflow`, !scroll.hscrollbar_visible &&
        h.upper - h.lower <= h.page_size && child.width <= scroll.width);
    check(`${name} scrolls only on overflow`, v.page_size > 0 && v.upper >= minimum &&
        scroll.vscrollbar_visible === overflow && overflow === (natural > v.page_size));
    if (overflow) {
        const bar = scroll.get_vscroll_bar();
        check(`${name} scrollbar has its own space`,
            child.x + child.width <= bar.x || bar.x + bar.width <= child.x);
    }
    return overflow;
}

function inView(scroll, actor) {
    const [, top] = scroll.get_transformed_position();
    const [, y] = actor.get_transformed_position();
    return y >= top - 1 && y + actor.height <= top + scroll.height + 1;
}

async function frames(scene, count = 1) {
    if (GLib.getenv('VEAZY_DEMO_FRAMES') !== '1') return;
    await pause(120);
    for (let n = 0; n < count; n++)
        await screenshot(`demo-${scene}-${String(n).padStart(2, '0')}`);
}

export default class Test extends Extension {
    enable() {
        GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 4, () => {
            this._run().catch(error => {
                console.error(`VEAZY_SHELL_FAIL ${error.message}: ${error.stack}`);
            }).finally(() => GLib.timeout_add(GLib.PRIORITY_DEFAULT, 300, () => {
                global.context.terminate(); return GLib.SOURCE_REMOVE;
            }));
            return GLib.SOURCE_REMOVE;
        });
    }
    async _run() {
        const ext = Main.extensionManager.lookup('veazy@xenophon81.github.io');
        check('extension loaded without errors', ext?.state === 1 && !ext.errors?.length);
        const i = ext.stateObj._indicator;
        const c = i._client;
        check('native panel starts mock and disconnected', c.mode === 'mock' && c.state === 'disconnected' && !c._worker);
        Main.overview.hide();
        await pause(400);
        const monitor = Main.layoutManager.primaryMonitor;
        const size = `${monitor.width}x${monitor.height}`;
        check(`requested monitor active (actual ${size})`, size === GLib.getenv('VEAZY_TEST_SIZE'));
        const settings = new Gio.Settings({schema_id: 'org.gnome.desktop.interface'});
        const scale = settings.get_double('text-scaling-factor');
        check('requested text scale active', scale === Number(GLib.getenv('VEAZY_TEST_TEXT_SCALE')));
        let discoveryCalls = 0;
        const discover = c.scanAndConnect;
        c.scanAndConnect = () => { discoveryCalls++; };
        i.menu.open();
        await pause(300);
        check('first panel opening starts Bluetooth discovery once', i.menu.isOpen && c.mode === 'live' && discoveryCalls === 1);
        c.scanAndConnect = discover;
        c.setMode('mock');
        await pause(500);
        check('header shows loaded version', i._body.get_first_child().get_child_at_index(1).get_first_child().text === `Veazy · ${i._extension.metadata['version-name']}`);
        check('updater is idle and install hidden until a check', !i._updateProcess && !i._installUpdate.visible && i._checkUpdate.reactive);
        check('mode selection lives in settings', i._demoButton.get_parent().get_parent() === i._pages.settings && !i._pages.settings.visible);
        check('unknown battery is hidden from bar and header', !i._barBattery.text.includes('%') && !i._battery.visible);
        layout(i, 'disconnected');
        await screenshot('disconnected');
        c.scan(); await pause(350);
        check('scan never auto-selects', c.devices.length === 1 && c.selectedDeviceId === '');
        layout(i, 'devices');
        i._selectTab('settings');
        await pause(150);
        const listOverflow = layout(i, 'disconnected-settings');
        if (monitor.height >= 1080 && scale <= 1.25)
            check('settings fit with one search result', !listOverflow);
        const devices = c.devices;
        c.devices = Array.from({length: 6}, (_, id) => ({id: String(id), name: '<b>VZ</b>' + 'x'.repeat(80)}));
        c._changed(); await pause(150);
        layout(i, 'long-devices');
        const row = i._deviceList.get_first_child();
        check('long name stays plain and leaves a connect button', row.get_first_child().text === c.devices[0].name &&
            row.get_last_child().x + row.get_last_child().width <= row.width);
        c.devices = devices;
        c._changed();
        i._selectTab('control');
        c.selectDevice('mock-veazy'); c.connectDevice();
        await pause(300);
        check('explicit demo connect does not heat', c.snapshot.heater_mode === 0 && c.state === 'ready');
        check('demo battery visible and marked', i._barBattery.text.includes('82%') && i._barBattery.text.includes('D'));
        const live = Object.create(c);
        Object.defineProperties(live, {mode: {value: 'live'}, canControl: {value: true}, stale: {value: false}});
        i._client = live;
        i._share.emit('clicked', 1);
        check('no surprise buttons under pointer', !i._bridge.Propose(i._bridge.token, 'target', 175));
        i.menu.close();
        await pause(250);
        const remote = (method, args) => new Promise((resolve, reject) =>
            Gio.DBus.session.call('org.gnome.Shell', '/io/github/xenophon81/Veazy', 'io.github.xenophon81.Veazy1',
                method, args, null, 0, 1000, null, (conn, res) => {
                    try { resolve(conn.call_finish(res).deepUnpack()[0]); } catch (e) { reject(e); }
                }));
        const token = JSON.parse(await remote('Status', null)).token;
        const proposed = await remote('Propose', new GLib.Variant('(ssi)', [token, 'target', 175]));
        i.menu.open();
        await pause(250);
        check('desktop request is visible without execution', proposed && i._proposal.visible && c.snapshot.target_temperature_c === 185);
        layout(i, 'request');
        check('confirmation actions in view', inView(i._scroll, i._proposal.get_last_child()));
        await screenshot('request');
        await frames('request');
        i._share.emit('clicked', 1);
        i._client = c; i._render();
        check('unsharing removes pending request', !i._proposal.visible && !i._bridge);
        check('measurement remains unavailable', c.snapshot.current_temperature_c === null && !i._measured.text.includes('185'));
        const keyboard = Clutter.get_default_backend().get_default_seat().create_virtual_device(Clutter.InputDeviceType.KEYBOARD_DEVICE);
        function key(symbol) {
            keyboard.notify_keyval(GLib.get_monotonic_time(), symbol, Clutter.KeyState.PRESSED);
            keyboard.notify_keyval(GLib.get_monotonic_time(), symbol, Clutter.KeyState.RELEASED);
        }
        const pointer = Clutter.get_default_backend().get_default_seat().create_virtual_device(Clutter.InputDeviceType.POINTER_DEVICE);
        async function click(actor) {
            const [x, y] = actor.get_transformed_position();
            const [w, h] = actor.get_transformed_size();
            pointer.notify_absolute_motion(GLib.get_monotonic_time(), x + w / 2, y + h / 2);
            await pause(100);
            pointer.notify_button(GLib.get_monotonic_time(), 1, Clutter.ButtonState.PRESSED);
            await pause(60);
            pointer.notify_button(GLib.get_monotonic_time(), 1, Clutter.ButtonState.RELEASED);
            await pause(250);
        }
        await pause(200);
        await click(i._targetEntry);
        check('entry takes pointer focus', i._targetEntry.clutter_text.has_key_focus());
        i._targetEntry.set_text('20');
        i._targetEntry.clutter_text.set_cursor_position(-1);
        c._changed();
        key(Clutter.KEY_0);
        await pause(150);
        check('focused entry accepts keyboard input without applying', i._draftTarget === 200 && c.snapshot.target_temperature_c === 185);
        key(Clutter.KEY_BackSpace);
        await pause(150);
        layout(i, 'invalid');
        check('invalid draft explains its allowed range', i._targetNotice.visible && !i._apply.reactive && c.snapshot.target_temperature_c === 185);
        i._targetEntry.set_text('185');
        c.setTarget(200);
        i._dirtyTarget = false; i._render();
        check('blocked boost explains the effective target limit', !i._modeButtons[2].reactive && i._boostLimitNotice.visible);
        c.setTarget(185);
        i._plus.emit('clicked', 1);
        check('temperature editing only changes draft', i._draftTarget === 186 && c.snapshot.target_temperature_c === 185);
        i._apply.emit('clicked', 1);
        check('apply sends explicit target, leaves heater off', c.snapshot.target_temperature_c === 186 && c.snapshot.heater_mode === 0);
        c.setTarget(185);
        await pause(200);
        const controlOverflow = layout(i, 'control');
        if (monitor.height >= 768 && scale <= 1.25)
            check('connected controls fit', !controlOverflow);
        await screenshot('control');
        i._modeButtons[1].emit('clicked', 1);
        check('heating only follows explicit button', c.snapshot.heater_mode === 1);
        c.snapshot = {...c.snapshot, setpoint_reached: false, charging: true}; c._changed();
        check('warming and charging use confirmed state', i._visualState().warming && i._visualState().charging);
        settings.set_boolean('enable-animations', false); await pause(100);
        check('reduced motion has no animation timer', !i._animationId);
        settings.set_boolean('enable-animations', true); await pause(100);
        if (i._settings.enable_animations || Meta.is_wayland_compositor())
            check('animation preference restarts visible animation', Boolean(i._animationId));
        else
            check('shell still inhibits animation under nested X11', !i._animationId);
        await pause(150);
        const title = i._body.get_first_child().get_child_at_index(1).get_first_child();
        check('loaded version fits next to charging battery',
            title.width >= title.get_preferred_width(-1)[1] && !title.clutter_text.get_layout().is_ellipsized());
        await screenshot('warming-charging');
        await frames('warming', 16);
        c.setHeaterMode(2);
        check('boost gets its own visual mode', i._visualState().boost && i._heaterStatus.text.includes('Boost'));
        i._targetEntry.set_text('200');
        check('draft over active boost limit is explained and cannot be applied', i._targetNotice.visible && !i._apply.reactive && c.snapshot.target_temperature_c === 185);
        i._dirtyTarget = false; i._render();
        await pause(150); await screenshot('boost');
        if (GLib.getenv('VEAZY_DEMO_FRAMES') === '1') {
            await frames('boost', 12);
            c.setHeaterMode(3);
            await frames('superboost', 12);
            c.setHeaterMode(2);
        }
        c.snapshot = {...c.snapshot, setpoint_reached: true, charging: false}; c._changed();
        check('target reached stops warming pulse', !i._visualState().warming);
        const close = i._body.get_first_child().get_last_child();
        await click(close);
        check('click closes panel and preserves connection and mode', !i.menu.isOpen && c.state === 'ready' && c.snapshot.heater_mode === 2);
        check('closing panel stops animation source', i._animationId === 0);
        i.menu.open();
        i._modeButtons[0].emit('clicked', 1);
        i._selectTab('plants');
        await pause(200);
        check('native plants page opens', i._pages.plants.visible && !i._pages.control.visible);
        check('plants fit', !layout(i, 'plants'));
        await screenshot('plants');
        await frames('plants');
        i._selectTab('settings');
        await pause(150);
        check('native settings page opens', i._pages.settings.visible && !i._pages.control.visible);
        const scroll = i._scroll;
        const overflow = layout(i, 'settings');
        if (monitor.height >= 1080 && scale <= 1.25)
            check('settings fit on full HD and larger', !overflow);
        if (monitor.height <= 768)
            check('settings have an active vertical scrollbar on short displays', overflow);
        i._settingButtons.vibration.emit('clicked', 1);
        check('setting requires explicit button', c.snapshot.vibration === false);
        await screenshot('settings');
        i._findButton.grab_key_focus();
        await pause(350);
        check('last settings button is fully reachable on focus',
            i._findButton.has_key_focus() && inView(scroll, i._findButton));
        await screenshot('settings-bottom');
        i._tabs.settings.grab_key_focus();
        await pause(350);
        check('focus scrolls back to tabs', inView(scroll, i._tabs.settings));
        scroll.vadjustment.value = scroll.vadjustment.upper - scroll.vadjustment.page_size;
        await pause(150);
        check('last settings button is fully reachable after scrolling', inView(scroll, i._findButton));
        i._selectTab('about'); await pause(150);
        check('tab switch starts at top', scroll.vadjustment.value === 0);
        layout(i, 'about');
        await screenshot('about');
        c.error = '<b>Test</b> & ' + 'x'.repeat(980);
        c._changed(); await pause(150);
        layout(i, 'long-error');
        check('error stays plain and wraps', i._errorLabel.text === c.error && i._errorLabel.height > i._connectionLabel.height);
        c.error = '';
        c._changed();
        for (let n = 0; n < 3; n++) {
            i.menu.close();
            await pause(200);
            i.menu.open();
            await pause(250);
            check('reopening preserves connection and top position', i.menu.isOpen &&
                scroll.vadjustment.value === 0 && c.state === 'ready' && !c._worker);
        }
        layout(i, 'reopened');
        i._selectTab('control');
        c.snapshot = {...c.snapshot, stale: true}; c._changed();
        await pause(150);
        layout(i, 'stale');
        check('stale battery immediately disappears', !i._barBattery.text.includes('%') && i._battery.text === '—');
        check('stale target is not presented as confirmed', i._temperature.text === '—');
        check('stale status stops all animations', !i._animationId && !i._visualState().heating && !i._visualState().charging);
        c.disconnectDevice();
        check('disconnect keeps heater unknown', c.snapshot.heater_mode === null);
        key(Clutter.KEY_Escape);
        await pause(200);
        check('Escape closes native panel', !i.menu.isOpen);
        ext.stateObj.disable();
        check('disable destroys service and timers', c._destroyed && !c._watchdog && !c._worker && !i._animationId);
        ext.stateObj.enable();
        check('enable creates one fresh indicator', ext.stateObj._indicator._client.state === 'disconnected' && !ext.stateObj._indicator._client._worker);
        const desktop = GLib.getenv('VEAZY_TEST_DESKTOP');
        if (desktop) {
            const test = Gio.Subprocess.new(['/usr/bin/python3', desktop], 0);
            await test.wait_check_async(null);
            check('GTK smoke test exited successfully', test.get_successful());
        }
        console.log(`VEAZY_SHELL_OK ${count}`);
    }
    disable() {}
}
