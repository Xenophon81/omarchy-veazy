// SPDX-License-Identifier: AGPL-3.0-only
// Original native St UI; visual direction: Reactive Volcano App by Tristan Teufel.
import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import GObject from 'gi://GObject';
import Pango from 'gi://Pango';
import St from 'gi://St';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import {ensureActorVisibleInScrollView} from 'resource:///org/gnome/shell/misc/animationUtils.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PanelMenu from 'resource:///org/gnome/shell/ui/panelMenu.js';
import * as PopupMenu from 'resource:///org/gnome/shell/ui/popupMenu.js';
import {DesktopBridge} from './desktop.js';
import {VeazyClient} from './backend.js';
import {translator} from './i18n.js';
import {targetAllowed} from './model.js';

const CENTER = Clutter.ActorAlign.CENTER;
function label(text = '', style = '', props = {}) {
    // All dynamic text uses Clutter.Text's plain text API. Never set_markup().
    return new St.Label({text: String(text), style_class: style, y_align: CENTER, ...props});
}
function wrapped(text, style = 'veazy-note') {
    const actor = label(text, style, {x_expand: true});
    actor.clutter_text.line_wrap = true;
    actor.clutter_text.line_wrap_mode = Pango.WrapMode.WORD_CHAR;
    actor.clutter_text.ellipsize = Pango.EllipsizeMode.NONE;
    return actor;
}
function box(vertical = false, style = '', props = {}) {
    return new St.BoxLayout({vertical, style_class: style, ...props});
}
function button(text, action, style = '') {
    const actor = new St.Button({style_class: `veazy-button ${style}`, can_focus: true,
        reactive: true, track_hover: true, accessible_name: text, label: text});
    actor.connect('clicked', action);
    return actor;
}
function sensitive(actor, enabled) {
    actor.reactive = Boolean(enabled);
    actor.can_focus = Boolean(enabled);
    if (enabled) actor.remove_style_pseudo_class('disabled');
    else actor.add_style_pseudo_class('disabled');
}
function active(actor, enabled) {
    if (enabled) actor.add_style_pseudo_class('checked');
    else actor.remove_style_pseudo_class('checked');
}

const VeazyIndicator = GObject.registerClass(class VeazyIndicator extends PanelMenu.Button {
    _init(extension) {
        super._init(0.0, 'Veazy', false);
        this._extension = extension;
        this._t = translator();
        this._draftTarget = null;
        this._dirtyTarget = false;
        this._offsetDrafts = {};
        this._devicesKey = '';
        this._tab = 'control';
        this._initialDiscovery = false;
        this._animationId = 0;
        this._settings = St.Settings.get();
        this._animationSignal = this._settings.connect('notify::enable-animations', () => this._syncAnimation());
        const icon = new Gio.FileIcon({file: Gio.File.new_for_path(`${extension.path}/assets/veazy-symbolic.svg`)});
        const bar = box(false, 'panel-status-menu-box');
        bar.add_child(new St.Icon({gicon: icon, style_class: 'system-status-icon'}));
        this._barBattery = label('', 'veazy-bar-battery');
        bar.add_child(this._barBattery);
        this.add_child(bar);
        this.menu.actor.add_style_class_name('veazy-menu');
        this._build(icon);
        this._client = new VeazyClient({path: extension.path, onChange: () => this._render()});
        this.menu.connect('open-state-changed', (_menu, open) => {
            if (open) {
                this._scrollToTop();
                if (!this._initialDiscovery) {
                    this._initialDiscovery = true;
                    this._client.setMode('live');
                    this._client.scanAndConnect();
                }
                this._render();
            }
            if (!open) this._bridge?.clear();
            this._syncAnimation();
        });
        global.stage.connectObject('notify::key-focus', () => {
            const focus = global.stage.key_focus;
            if (this.menu.isOpen && focus && this._scroll.get_child().contains(focus))
                ensureActorVisibleInScrollView(this._scroll, focus);
        }, this);
        this._render();
    }

    _build(icon) {
        const t = this._t;
        const section = new PopupMenu.PopupMenuSection();
        this.menu.addMenuItem(section);
        // PanelMenu.Button caps the entire popup to the work area. Only the
        // scroll view can shrink below its natural height, leaving the header fixed.
        this._scroll = new St.ScrollView({style_class: 'veazy-scroll', overlay_scrollbars: false,
            hscrollbar_policy: St.PolicyType.NEVER, vscrollbar_policy: St.PolicyType.AUTOMATIC});
        this._body = box(true, 'veazy-body');
        section.box.add_child(this._body);
        const content = box(true, 'veazy-content');
        this._scroll.set_child(content);

        const header = box(false, 'veazy-header');
        const logo = new St.Bin({style_class: 'veazy-logo', child: new St.Icon({gicon: icon, icon_size: 25})});
        header.add_child(logo);
        const title = box(true, 'veazy-title-group', {x_expand: true});
        const version = String(this._extension.metadata['version-name'] ?? this._extension.metadata.version);
        title.add_child(label(`Veazy · ${version}`, version.includes('-') ? 'veazy-title veazy-preview' : 'veazy-title'));
        this._connectionLabel = label('', 'veazy-subtitle');
        title.add_child(this._connectionLabel);
        header.add_child(title);
        this._battery = label('—', 'veazy-battery');
        const batteryBox = box(true, 'veazy-battery-group');
        batteryBox.add_child(this._battery);
        this._chargeTrack = new St.DrawingArea({height: 5, x_expand: true, visible: false});
        this._chargeTrack.connect('repaint', area => this._paintCharge(area));
        batteryBox.add_child(this._chargeTrack);
        header.add_child(batteryBox);
        const close = new St.Button({style_class: 'veazy-button veazy-close',
            reactive: true, can_focus: true, track_hover: true, y_align: CENTER,
            child: new St.Icon({icon_name: 'window-close-symbolic', icon_size: 16})});
        close.connect('clicked', () => this.menu.close());
        close.accessible_name = t('close');
        header.add_child(close);
        this._body.add_child(header);
        this._proposal = box(true, 'veazy-card', {visible: false});
        this._proposalText = wrapped('');
        this._proposal.add_child(this._proposalText);
        const actions = box(false, 'veazy-segment');
        actions.add_child(button(t('dismissRequest'), () => this._bridge?.clear()));
        actions.add_child(button(t('confirmRequest'), () => this._bridge?.confirm(), 'veazy-primary'));
        this._proposal.add_child(actions);
        content.add_child(this._proposal);
        this._body.add_child(this._scroll);


        this._errorBox = box(true, 'veazy-error');
        this._errorLabel = wrapped('');
        this._errorBox.add_child(this._errorLabel);
        content.add_child(this._errorBox);
        this._pendingLabel = wrapped('', 'veazy-status-notice');
        content.add_child(this._pendingLabel);

        this._connectionBox = box(true, 'veazy-card veazy-connection-card');
        this._connectionBox.add_child(wrapped(t('nearby')));
        this._scanButton = button(t('scan'), () => this._client.scan(), 'veazy-primary');
        this._connectionBox.add_child(this._scanButton);
        this._deviceList = box(true, 'veazy-device-list');
        this._connectionBox.add_child(this._deviceList);
        content.add_child(this._connectionBox);
        this._disconnectButton = button(t('disconnect'), () => this._client.disconnectDevice(), 'veazy-disconnect');
        content.add_child(this._disconnectButton);

        const tabs = box(false, 'veazy-tabs');
        this._tabs = {};
        this._pages = {};
        for (const key of ['control', 'plants', 'settings', 'about']) {
            const tab = button(t(key), () => this._selectTab(key), 'veazy-tab');
            tab.x_expand = true;
            tabs.add_child(tab);
            this._tabs[key] = tab;
        }
        content.add_child(tabs);
        for (const key of ['control', 'plants', 'settings', 'about']) {
            const page = box(true, `veazy-page veazy-${key}`);
            this._pages[key] = page;
            content.add_child(page);
        }
        this._buildControl();
        this._buildPlants();
        this._buildSettings();
        this._buildAbout();
        this._selectTab('control');
    }

    _buildControl() {
        const t = this._t;
        const page = this._pages.control;
        const gauge = new St.Widget({layout_manager: new Clutter.BinLayout(), style_class: 'veazy-gauge',
            x_expand: true, height: 225, accessible_name: t('target')});
        this._ring = new St.DrawingArea({x_expand: true, y_expand: true});
        this._ring.connect('repaint', area => this._paintRing(area));
        gauge.add_child(this._ring);
        const gaugeText = box(true, 'veazy-gauge-text', {x_align: CENTER, y_align: CENTER, width: 245});
        const caption = label(t('target'), 'veazy-eyebrow veazy-gauge-caption', {x_align: CENTER});
        caption.clutter_text.ellipsize = Pango.EllipsizeMode.NONE;
        caption.clutter_text.set_line_alignment(Pango.Alignment.CENTER);
        gaugeText.add_child(caption);
        this._temperature = label('—', 'veazy-temperature', {x_align: CENTER});
        gaugeText.add_child(this._temperature);
        this._heaterStatus = label(t('unknown'), 'veazy-heater-status', {x_align: CENTER});
        gaugeText.add_child(this._heaterStatus);
        gauge.add_child(gaugeText);
        page.add_child(gauge);
        const measurement = box(false, 'veazy-measurement');
        measurement.add_child(label(t('measured'), 'veazy-note', {x_expand: true}));
        this._measured = label(t('unavailable'), 'veazy-measured-value');
        measurement.add_child(this._measured);
        page.add_child(measurement);

        page.add_child(label(t('heaterMode'), 'veazy-eyebrow'));
        const modes = box(false, 'veazy-segment veazy-modes');
        this._modeButtons = [];
        for (const [mode, key] of ['heaterOff', 'heaterOn', 'boost', 'superboost'].entries()) {
            const actor = button(t(key), () => this._client.setHeaterMode(mode), 'veazy-mode-button');
            actor.x_expand = true;
            modes.add_child(actor);
            this._modeButtons.push(actor);
        }
        page.add_child(modes);
        this._boostLimitNotice = wrapped(t('boostLimitNotice'));
        page.add_child(this._boostLimitNotice);

        const editor = box(true, 'veazy-card veazy-target-card');
        const editorTitle = box(false, 'veazy-editor-heading');
        editorTitle.add_child(label(t('base'), 'veazy-eyebrow', {x_expand: true}));
        this._draftLabel = label('', 'veazy-draft');
        editorTitle.add_child(this._draftLabel);
        editor.add_child(editorTitle);
        const targetRow = box(false, 'veazy-target-row');
        this._minus = button('−', () => this._changeTarget(-1), 'veazy-step');
        this._minus.accessible_name = `${t('decrease')} ${t('base')}`;
        targetRow.add_child(this._minus);
        this._targetEntry = new St.Entry({text: '', hint_text: '—', style_class: 'veazy-target-entry',
            can_focus: true, x_expand: false, accessible_name: t('base'), input_purpose: Clutter.InputContentPurpose.DIGITS});
        // A snapshot can change the text before Clutter has an input focus.
        // Only send cursor/surrounding text updates while editing.
        const input = this._targetEntry.clutter_text;
        input.editable = false;
        input.connect('key-focus-in', () => { input.editable = this._client.canControl; });
        input.connect('key-focus-out', () => { input.editable = false; });
        this._targetEntry.clutter_text.set_max_length(3);
        this._targetEntry.clutter_text.set_line_alignment(Pango.Alignment.CENTER);
        this._targetEntry.clutter_text.connect('text-changed', () => {
            if (this._updatingEntry) return;
            const text = this._targetEntry.get_text();
            this._draftTarget = /^\d{2,3}$/.test(text) ? Number(text) : null;
            this._dirtyTarget = true;
            this._updateEditor();
        });
        const targetValue = box(false, 'veazy-target-value', {x_expand: true, x_align: CENTER});
        targetValue.add_child(this._targetEntry);
        targetValue.add_child(label('°C', 'veazy-unit'));
        targetRow.add_child(targetValue);
        this._plus = button('+', () => this._changeTarget(1), 'veazy-step veazy-step-plus');
        this._plus.accessible_name = `${t('increase')} ${t('base')}`;
        targetRow.add_child(this._plus);
        editor.add_child(targetRow);
        this._apply = button(t('apply'), () => {
            if (this._client.setTarget(this._draftTarget)) {
                this._dirtyTarget = false;
                this._render();
            }
        }, 'veazy-primary veazy-apply');
        editor.add_child(this._apply);
        this._targetNotice = wrapped('');
        editor.add_child(this._targetNotice);
        page.add_child(editor);
        page.add_child(wrapped(t('measureNotice')));
    }

    _buildPlants() {
        const t = this._t;
        const page = this._pages.plants;
        page.add_child(wrapped(t('plantsNotice')));
        for (const [name, latin, description] of [
            [t('cannabis'), 'Cannabis sativa L.', t('cannabisInfo')],
            [t('chamomile'), 'Matricaria chamomilla L.', t('chamomileInfo')],
        ]) {
            const card = box(true, 'veazy-card veazy-plant-card');
            card.add_child(label(name, 'veazy-plant-name'));
            card.add_child(label(latin, 'veazy-plant-latin'));
            card.add_child(wrapped(description));
            card.add_child(wrapped(t('plantEvidence')));
            page.add_child(card);
        }
    }

    _buildSettings() {
        const t = this._t;
        const page = this._pages.settings;
        page.add_child(label(t('connectionMode'), 'veazy-eyebrow'));
        const modeRow = box(false, 'veazy-segment');
        this._demoButton = button(t('demo'), () => this._client.setMode('mock'), 'veazy-segment-button');
        this._liveButton = button(t('bluetooth'), () => this._client.setMode('live'), 'veazy-segment-button');
        this._demoButton.x_expand = this._liveButton.x_expand = true;
        modeRow.add_child(this._demoButton);
        modeRow.add_child(this._liveButton);
        page.add_child(modeRow);
        this._modeNotice = wrapped(t('demoNotice'), 'veazy-mode-notice');
        page.add_child(this._modeNotice);
        this._share = button(t('shareDesktop'), () => {
            if (this._bridge) {
                this._bridge.destroy();
                this._bridge = null;
            } else if (this._client.mode === 'live' && this._client.canControl) {
                this._bridge = new DesktopBridge(this._client, request => {
                    this._proposal.visible = Boolean(request);
                    if (!request) return;
                    const mode = t(['heaterOff', 'heaterOn', 'boost', 'superboost'][request.mode]);
                    const action = request.kind === 'target' ? `${t('base')} ${request.value} °C` : mode;
                    this._proposalText.text = `${t('localRequest')} · ${action}` +
                        (request.mode ? ` → ${request.effective} °C` : '');
                    this._scrollToTop();
                }, () => this.menu.isOpen);
            }
            this._render();
        });
        page.add_child(this._share);


        page.add_child(label(t('deviceSettings'), 'veazy-eyebrow'));
        page.add_child(wrapped(t('settingsNotice')));
        this._settingButtons = {};
        for (const key of ['vibration', 'charge_current_optimization', 'charge_voltage_limit',
            'boost_visualization', 'boost_timeout_disabled', 'permanent_bluetooth']) {
            const row = box(false, 'veazy-setting-row');
            row.add_child(wrapped(t(key), 'veazy-setting-name'));
            const actor = button('—', () => this._client.setSetting(key, !this._client.snapshot[key]), 'veazy-switch');
            row.add_child(actor);
            this._settingButtons[key] = actor;
            page.add_child(row);
        }
        this._valueEditors = {};
        for (const [key, min, max] of [['boost', 1, 99], ['superboost', 1, 99], ['brightness', 1, 9]]) {
            const row = box(true, 'veazy-card veazy-small-editor');
            row.add_child(label(t(key === 'boost' ? 'boostOffset' : key === 'superboost' ? 'superOffset' : 'brightness'), 'veazy-setting-name'));
            const controls = box(false, 'veazy-small-controls');
            const change = delta => {
                const old = this._offsetDrafts[key] ?? this._client.snapshot[key === 'brightness' ? key : `${key}_offset_c`];
                if (typeof old !== 'number') return;
                this._offsetDrafts[key] = Math.max(min, Math.min(max, old + delta));
                this._render();
            };
            const minus = button('−', () => change(-1), 'veazy-small-step');
            const value = label('—', 'veazy-offset-value', {x_expand: true, x_align: CENTER});
            const plus = button('+', () => change(1), 'veazy-small-step');
            const apply = button(t('apply'), () => {
                const v = this._offsetDrafts[key];
                const sent = key === 'brightness' ? this._client.setSetting(key, v) : this._client.setOffset(key, v);
                if (sent) delete this._offsetDrafts[key];
                this._render();
            }, 'veazy-small-apply');
            for (const actor of [minus, value, plus, apply]) controls.add_child(actor);
            row.add_child(controls);
            page.add_child(row);
            this._valueEditors[key] = {minus, plus, value, apply};
        }
        page.add_child(wrapped(t('limitNotice')));
        this._findButton = button(t('find'), () => this._client.findDevice());
        page.add_child(this._findButton);
    }

    _buildAbout() {
        const t = this._t;
        const page = this._pages.about;
        page.add_child(label(t('details'), 'veazy-eyebrow'));
        this._detailValues = {};
        for (const key of ['firmware_version', 'serial_number', 'heater_runtime_minutes',
            'charging_time_minutes', 'analysis_code', 'analysis_category']) {
            const row = box(false, 'veazy-detail-row');
            row.add_child(label(t(key), 'veazy-note', {x_expand: true}));
            const value = label('—', 'veazy-detail-value');
            row.add_child(value);
            page.add_child(row);
            this._detailValues[key] = value;
        }
        this._diagnoseButton = button(t('diagnose'), () => this._client.diagnose());
        page.add_child(this._diagnoseButton);
        const credits = box(true, 'veazy-card veazy-credits');
        credits.add_child(label(t('native'), 'veazy-credits-title'));
        credits.add_child(label(`Veazy ${this._extension.metadata['version-name'] ?? this._extension.metadata.version} · GNOME Shell 46`, 'veazy-note'));
        this._checkUpdate = button(t('checkUpdate'), () => this._runUpdate(false));
        credits.add_child(this._checkUpdate);
        this._installUpdate = button(t('installUpdate'), () => this._runUpdate(true));
        this._installUpdate.visible = false;
        credits.add_child(this._installUpdate);
        this._updateStatus = wrapped('');
        this._updateStatus.hide();
        credits.add_child(this._updateStatus);
        credits.add_child(button(t('updates'), () => {
            Gio.AppInfo.launch_default_for_uri('https://github.com/Xenophon81/omarchy-veazy/releases', null);
        }));
        credits.add_child(wrapped(t('updateNotice')));
        credits.add_child(wrapped(t('aboutText')));
        credits.add_child(label(t('credits'), 'veazy-eyebrow'));
        credits.add_child(wrapped(t('attribution'), 'veazy-credit-link'));
        credits.add_child(button('github.com/firsttris/reactive-volcano-app', () => {
            Gio.AppInfo.launch_default_for_uri('https://github.com/firsttris/reactive-volcano-app', null);
        }, 'veazy-source-link'));
        credits.add_child(wrapped(t('reference')));
        credits.add_child(wrapped(t('license')));
        page.add_child(credits);
        page.add_child(wrapped(t('hardware')));
    }

    _runUpdate(apply) {
        if (this._updateProcess) return;
        const t = this._t;
        this._updateStatus.text = t(apply ? 'installingUpdate' : 'checkingUpdate');
        this._updateStatus.show();
        sensitive(this._checkUpdate, false);
        sensitive(this._installUpdate, false);
        try {
            const argv = ['python3', `${this._extension.path}/scripts/gnome-extension`,
                'online', '--current', String(this._extension.metadata['version-name'])];
            if (apply) argv.push('--apply');
            const process = Gio.Subprocess.new(argv,
                Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_PIPE);
            this._updateProcess = process;
            process.communicate_utf8_async(null, null, (source, result) => {
                try {
                    const [, stdout] = source.communicate_utf8_finish(result);
                    if (this._updateDestroyed) return;
                    if (!source.get_successful() || stdout.length > 4096) throw new Error('Update failed');
                    const data = JSON.parse(stdout);
                    if (!['current', 'available', 'installed'].includes(data.status)) throw new Error('Invalid update response');
                    this._installUpdate.visible = data.status === 'available';
                    this._updateStatus.text = t(`update_${data.status}`) +
                        (typeof data.version === 'string' ? ` ${data.version.slice(0, 32)}` : '');
                } catch (_) {
                    if (!this._updateDestroyed) this._updateStatus.text = t('updateFailed');
                } finally {
                    this._updateProcess = null;
                    if (!this._updateDestroyed) {
                        sensitive(this._checkUpdate, true);
                        sensitive(this._installUpdate, true);
                    }
                }
            });
        } catch (_) {
            this._updateStatus.text = t('updateFailed');
            sensitive(this._checkUpdate, true);
            sensitive(this._installUpdate, true);
        }
    }

    _scrollToTop() {
        const adjustment = this._scroll.vadjustment;
        adjustment.remove_transition('value');
        adjustment.value = adjustment.lower;
    }

    _selectTab(key) {
        if (this._tab !== key) this._scrollToTop();
        this._tab = key;
        for (const name of Object.keys(this._tabs)) {
            this._pages[name].visible = name === key;
            active(this._tabs[name], name === key);
        }
        this._syncAnimation();
    }

    _changeTarget(delta) {
        if (!this._client.canControl) return;
        const value = this._draftTarget ?? this._client.snapshot.target_temperature_c;
        if (typeof value !== 'number') return;
        this._draftTarget = Math.max(40, Math.min(210, Math.round(value) + delta));
        this._dirtyTarget = true;
        this._setTargetText();
        this._updateEditor();
    }

    _setTargetText() {
        const text = typeof this._draftTarget === 'number' ? String(this._draftTarget) : '';
        if (this._targetEntry.get_text() === text) return;
        this._updatingEntry = true;
        this._targetEntry.set_text(text);
        this._updatingEntry = false;
    }

    _updateEditor() {
        if (!this._client) return;
        const s = this._client.snapshot;
        const value = this._draftTarget;
        const offset = s.heater_mode === 2 ? s.boost_offset_c : s.heater_mode === 3 ? s.superboost_offset_c : 0;
        const validValue = Number.isInteger(value) && value >= 40 && value <= 210;
        const allowed = this._client.canControl && targetAllowed(value, s.boost_offset_c, s.superboost_offset_c, s.heater_mode);
        sensitive(this._apply, allowed && this._dirtyTarget);
        this._draftLabel.text = this._dirtyTarget ? this._t('draft') : '';
        this._targetNotice.visible = this._dirtyTarget && this._client.canControl && (!validValue || (typeof offset === 'number' && value + offset > 210));
        this._targetNotice.text = this._t(validValue ? 'limitNotice' : 'invalidTarget');
        sensitive(this._minus, this._client.canControl && value > 40);
        sensitive(this._plus, this._client.canControl && value < 210);
        this._targetEntry.reactive = this._targetEntry.can_focus = this._client.canControl;
        const input = this._targetEntry.clutter_text;
        input.editable = this._client.canControl && input.has_key_focus();
    }

    _visualState() {
        const c = this._client;
        const s = c?.snapshot ?? {};
        const fresh = c?.state === 'ready' && !c.stale;
        const heating = fresh && s.heater_mode > 0;
        // Heater-off is not evidence that the device has cooled down.
        const measured = fresh && typeof s.current_temperature_c === 'number';
        const color = !fresh ? [0.4, 0.4, 0.45]
            : s.heater_mode === 3 ? [0.96, 0.30, 0.65]
            : s.heater_mode === 2 ? [0.65, 0.40, 1]
            : heating || (measured && s.current_temperature_c >= 40) ? [0.98, 0.45, 0.09]
            : measured ? [0.22, 0.72, 0.95] : [0.55, 0.55, 0.60];
        return {fresh, heating, color, charging: fresh && s.charging === true,
            warming: heating && s.setpoint_reached === false,
            boost: heating && s.heater_mode >= 2};
    }

    _syncAnimation() {
        const v = this._visualState();
        const animate = this.menu.isOpen && this._settings.enable_animations &&
            (v.charging || (this._tab === 'control' && (v.warming || v.boost)));
        if (!animate && this._animationId) {
            GLib.Source.remove(this._animationId);
            this._animationId = 0;
        } else if (animate && !this._animationId) {
            this._animationId = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 50, () => {
                this._ring.queue_repaint();
                this._chargeTrack.queue_repaint();
                return GLib.SOURCE_CONTINUE;
            });
        }
        this._ring.queue_repaint();
        this._chargeTrack.queue_repaint();
    }

    _paintCharge(area) {
        const [w, h] = area.get_surface_size();
        const cr = area.get_context();
        const v = this._visualState();
        cr.setSourceRGBA(0.16, 0.16, 0.19, 1);
        cr.rectangle(0, 0, w, h); cr.fill();
        if (v.charging) {
            const phase = this._animationId ? (GLib.get_monotonic_time() / 2000000) % 1 : 0.5;
            cr.setSourceRGBA(0.20, 0.83, 0.60, 1);
            for (const shift of [-1, 0, 1]) {
                cr.rectangle((phase + shift) * w, 0, w * 0.35, h); cr.fill();
            }
        }
        cr.$dispose();
    }

    _paintRing(area) {
        const [width, height] = area.get_surface_size();
        const cr = area.get_context();
        const radius = Math.min(width / 2 - 18, height / 2 - 14);
        const cx = width / 2;
        const cy = height / 2 + 4;
        const start = Math.PI * 0.75;
        const length = Math.PI * 1.5;
        cr.setLineCap(1);
        const arc = (lineWidth, color, alpha, from, to, r = radius) => {
            cr.setLineWidth(lineWidth);
            cr.setSourceRGBA(...color, alpha);
            cr.arc(cx, cy, r, from, to); cr.stroke();
        };
        arc(7, [0.145, 0.145, 0.165], 1, start, start + length);
        const s = this._client?.snapshot;
        const v = this._visualState();
        const offset = s?.heater_mode === 2 ? s.boost_offset_c : s?.heater_mode === 3 ? s.superboost_offset_c : 0;
        const target = v.fresh && Number.isInteger(s?.heater_mode) && typeof s?.target_temperature_c === 'number' && typeof offset === 'number' ? s.target_temperature_c + offset : null;
        if (target !== null) {
            const end = start + length * Math.max(0.01, Math.min(1, (target - 40) / 170));
            const seconds = this._animationId ? GLib.get_monotonic_time() / 1000000 : 0;
            const pulse = v.warming ? 0.5 + 0.5 * Math.sin(seconds * Math.PI * 1.4) : 0.4;
            if (v.heating) {
                // Layer translucent strokes for a soft halo around the fixed target.
                const glow = v.warming ? 0.35 + pulse * 0.65 : 0.2;
                for (let width = 32; width >= 10; width -= 2)
                    arc(width, v.color, glow * (36 - width) / 160, start, end);
            }
            arc(7, v.color, 1, start, end);
            if (v.warming)
                arc(2 + pulse * 2, [1, 0.95, 0.85], 0.3 + pulse * 0.6, start, end);
            if (v.boost) {
                // A moving outer accent denotes mode, never measured progress.
                const phase = this._animationId ? (seconds / 2) % 1 : 0.5;
                const from = start + phase * (length - 0.35);
                arc(3, v.color, 0.85, from, from + 0.35, radius + 11);
            }
        }
        cr.$dispose();
    }

    _render() {
        const c = this._client;
        if (!c) return;
        const t = this._t;
        const s = c.snapshot;
        const ready = c.state === 'ready';
        const fresh = ready && !c.stale;
        const mock = c.mode === 'mock';
        if (this._bridge && (mock || !fresh)) {
            this._bridge.destroy();
            this._bridge = null;
        }
        this._bridge?.sync();
        this._share.label = t(this._bridge ? 'stopDesktop' : 'shareDesktop');
        sensitive(this._share, Boolean(this._bridge) || (!mock && c.canControl));
        this._connectionLabel.text = mock && ready ? t('demoReady') : t(c.state);
        this._connectionLabel.set_style(fresh ? 'color: #34d399;' : '');
        active(this._demoButton, mock);
        active(this._liveButton, !mock);
        sensitive(this._demoButton, !c.switchingMode);
        sensitive(this._liveButton, !c.switchingMode);
        this._modeNotice.text = t(mock ? 'demoNotice' : 'liveNotice');
        const batteryKnown = fresh && Number.isInteger(s.battery_percent);
        this._battery.visible = batteryKnown;
        this._battery.text = batteryKnown ? `${s.charging === true ? 'ϟ ' : ''}${s.battery_percent}%` : '—';
        this._battery.accessible_name = `${t('battery')}: ${batteryKnown ? s.battery_percent + '%' : t('unavailable')}. ${t(s.charging === true ? 'charging' : s.charging === false ? 'notCharging' : 'chargeUnknown')}`;
        this._chargeTrack.visible = fresh && s.charging === true;
        this._barBattery.text = batteryKnown ? `${s.battery_percent}%${mock ? ' · D' : ''}` : mock ? 'D' : '';
        this.accessible_name = `Veazy · ${this._connectionLabel.text} · ${this._battery.accessible_name}`;
        this._errorBox.visible = Boolean(c.error);
        this._errorLabel.text = String(c.error || '').slice(0, 1024);
        this._pendingLabel.visible = c.pending || (ready && c.stale);
        this._pendingLabel.text = t(c.pending ? 'pending' : 'stale');
        this._connectionBox.visible = !ready;
        this._disconnectButton.visible = ready || ['connecting', 'initializing', 'disconnecting'].includes(c.state);
        sensitive(this._disconnectButton, c.state !== 'disconnecting');
        this._scanButton.label = t(mock ? 'startDemo' : 'scan');
        sensitive(this._scanButton, !c.pending && !c.busy && !c.switchingMode);
        const devicesKey = JSON.stringify(c.devices);
        if (devicesKey !== this._devicesKey) {
            this._devicesKey = devicesKey;
            this._deviceList.destroy_all_children();
            this._deviceList.visible = c.devices.length > 0;
            for (const device of c.devices) {
                const row = box(false, 'veazy-device-row');
                row.add_child(wrapped(device.name, 'veazy-device-name'));
                row.add_child(button(t('connect'), () => {
                    if (c.selectDevice(device.id)) c.connectDevice();
                }, 'veazy-connect-button'));
                this._deviceList.add_child(row);
            }
        }
        for (const row of this._deviceList.get_children()) {
            const connect = row.get_last_child();
            sensitive(connect, !c.busy && !c.pending && !ready);
        }
        if (!ready) {
            this._dirtyTarget = false;
            this._draftTarget = null;
            this._offsetDrafts = {};
        } else if (!this._dirtyTarget) {
            this._draftTarget = fresh ? s.target_temperature_c : null;
        }
        if (!this._dirtyTarget || !this._targetEntry.clutter_text.has_key_focus()) this._setTargetText();
        const offset = s.heater_mode === 2 ? s.boost_offset_c : s.heater_mode === 3 ? s.superboost_offset_c : 0;
        const effective = fresh && Number.isInteger(s.heater_mode) && typeof s.target_temperature_c === 'number' && typeof offset === 'number'
            ? s.target_temperature_c + offset : null;
        this._temperature.text = effective === null ? '—' : `${effective}°`;
        this._heaterStatus.set_style(`color: rgb(${this._visualState().color.map(value => Math.round(value * 255)).join(',')});`);
        this._heaterStatus.text = !fresh || !Number.isInteger(s.heater_mode) ? t('unknown')
            : s.heater_mode === 0 ? t('off') : `${s.heater_mode >= 2 ? t(s.heater_mode === 3 ? 'superboost' : 'boost') + ' · ' : ''}${t(s.setpoint_reached === true ? 'reached' : s.setpoint_reached === false ? 'heating' : 'unknown')}`;
        active(this._heaterStatus, fresh && s.heater_mode > 0);
        this._measured.text = fresh && typeof s.current_temperature_c === 'number' ? `${s.current_temperature_c} °C` : t('unavailable');
        for (const [mode, actor] of this._modeButtons.entries()) {
            active(actor, fresh && s.heater_mode === mode);
            const boost = mode === 2 ? s.boost_offset_c : mode === 3 ? s.superboost_offset_c : 0;
            const allowed = mode === 0 ? c.canSetHeaterOff : c.canControl && Number.isInteger(s.heater_mode)
                && typeof boost === 'number' && typeof s.target_temperature_c === 'number' && s.target_temperature_c + boost <= 210;
            sensitive(actor, allowed);
        }
        this._boostLimitNotice.visible = c.canControl && typeof s.target_temperature_c === 'number' &&
            [s.boost_offset_c, s.superboost_offset_c].some(value => typeof value === 'number' && s.target_temperature_c + value > 210);
        this._updateEditor();
        for (const [key, actor] of Object.entries(this._settingButtons)) {
            const value = fresh ? s[key] : null;
            actor.label = typeof value === 'boolean' ? t(value ? 'on' : 'offSetting') : '—';
            actor.accessible_name = `${t(key)}: ${actor.label}`;
            active(actor, value === true);
            sensitive(actor, c.canControl && typeof value === 'boolean');
        }
        for (const [key, editor] of Object.entries(this._valueEditors)) {
            const actual = s[key === 'brightness' ? key : `${key}_offset_c`];
            const value = this._offsetDrafts[key] ?? actual;
            editor.value.text = fresh && typeof value === 'number' ? `${key === 'brightness' ? '' : '+'}${value}${key === 'brightness' ? '/9' : '°'}` : '—';
            sensitive(editor.minus, c.canControl && typeof actual === 'number' && value > 1);
            sensitive(editor.plus, c.canControl && typeof actual === 'number' && value < (key === 'brightness' ? 9 : 99));
            sensitive(editor.apply, c.canControl && this._offsetDrafts[key] !== undefined && this._offsetDrafts[key] !== actual);
        }
        for (const [key, actor] of Object.entries(this._detailValues)) {
            const value = ready ? s[key] : null;
            actor.text = value === null || value === undefined ? '—' : String(value).slice(0, 128) + (key.endsWith('_minutes') ? ` ${t('minutes')}` : '');
        }
        sensitive(this._findButton, c.canControl);
        sensitive(this._diagnoseButton, c.canControl);
        this._syncAnimation();
    }

    destroy() {
        this._updateDestroyed = true;
        // Reap via communicate callback; allow an atomic installation to finish.
        if (this._animationId) GLib.Source.remove(this._animationId);
        this._animationId = 0;
        this._settings.disconnect(this._animationSignal);
        this._bridge?.destroy();
        this._bridge = null;
        this._client?.destroy();
        this._client = null;
        super.destroy();
    }
});

export default class VeazyExtension extends Extension {
    enable() {
        this._indicator = new VeazyIndicator(this);
        Main.panel.addToStatusArea(this.uuid, this._indicator, 0, 'right');
    }

    disable() {
        this._indicator?.destroy();
        this._indicator = null;
    }
}
