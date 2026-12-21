# SPDX-License-Identifier: AGPL-3.0-only
import math
from pathlib import Path
import time
import gi

gi.require_version('Gtk', '4.0')
from gi.repository import GLib, Gtk
from omarchy_veazy.protocol import effective_target
from link import Link

MODES = ['Uit', 'Verwarm', 'Boost', 'Superboost']
COLORS = [(0.48, 0.51, 0.59), (1, .44, .10), (.68, .43, 1), (1, .3, .65)]
DEMO = dict(target_temperature_c=180, boost_offset_c=10, superboost_offset_c=20,
            battery_percent=82, charging=False, heater_mode=1, setpoint_reached=False)


def box(parent, vertical=True, style=None):
    child = Gtk.Box(orientation=Gtk.Orientation.VERTICAL if vertical else Gtk.Orientation.HORIZONTAL,
                    spacing=12, hexpand=True)
    if style:
        child.add_css_class(style)
    parent.append(child)
    return child


def label(parent, text='', style='muted', center=False):
    item = Gtk.Label(label=text, xalign=.5 if center else 0, wrap=True)
    item.add_css_class(style)
    parent.append(item)
    return item


def temp(value):
    return '—' if value is None else f'{value:g} °C'


class Window(Gtk.ApplicationWindow):
    def __init__(self, app):
        super().__init__(application=app, title='Veazy Desktop', default_width=820)
        self.get_settings().set_property('gtk-application-prefer-dark-theme', True)
        self.css = Gtk.CssProvider()
        self.css.load_from_path(str(Path(__file__).with_name('style.css')))
        Gtk.StyleContext.add_provider_for_display(self.get_display(), self.css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        self.set_titlebar(Gtk.HeaderBar())
        # Let the row determine the minimum width and propagate its wrapped
        # height to the window manager. Shorter windows still scroll vertically.
        scroll = Gtk.ScrolledWindow(propagate_natural_height=True)
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        self.set_child(scroll)
        main = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12,
                       margin_start=24, margin_end=24, margin_top=12, margin_bottom=12)
        scroll.set_child(main)
        top = box(main, False)
        label(top, 'Veazy', 'title').set_hexpand(True)
        self.source = Gtk.DropDown.new_from_strings(['Demo', 'Meekijken', 'GNOME bedienen'])
        top.append(self.source)
        # A homogeneous stack reserves the tallest hint at the available width.
        self.hints = Gtk.Stack()
        for hint in [
            'Simulatie met voorbeeldgegevens. Alle knoppen werken alleen in de demo.',
            'Verbind via de widget. Hier zie je alleen nieuwe Bluetooth-metingen, zonder bediening.',
            'Verbind in de nieuwe widget en kies Instellingen → Delen met lokale apps. Bevestig elk verzoek in de widget.',
        ]:
            item = Gtk.Label(label=hint, xalign=0, wrap=True)
            item.add_css_class('muted')
            self.hints.add_child(item)
        main.append(self.hints)
        row = box(main, False)
        row.set_homogeneous(True)
        gauge = box(row, style='panel')
        self.badge = label(gauge, '', 'eyebrow', True)
        overlay = Gtk.Overlay()
        gauge.append(overlay)
        self.ring = Gtk.DrawingArea(content_width=270, content_height=270)
        self.ring.set_draw_func(self.draw)
        overlay.set_child(self.ring)
        center = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5, valign=Gtk.Align.CENTER)
        overlay.add_overlay(center)
        label(center, 'EFFECTIEF DOEL', 'muted', True)
        self.target = label(center, '', 'value', True)
        self.state = label(center, '', 'eyebrow', True)
        self.metrics = [label(gauge, '', 'muted', True) for _ in range(3)]
        controls = box(row, style='panel')
        label(controls, 'BEDIENING', 'eyebrow')
        label(controls, 'Basisdoel in °C')
        self.spin = Gtk.SpinButton.new_with_range(40, 210, 1)
        controls.append(self.spin)
        self.apply = Gtk.Button(label='Doel toepassen')
        self.apply.add_css_class('primary')
        self.apply.connect('clicked', self.apply_target)
        controls.append(self.apply)
        label(controls, 'Verwarmingsmodus')
        self.buttons = []
        for n, title in enumerate(MODES):
            if n % 2 == 0:
                line = box(controls, False)
                line.set_homogeneous(True)
            b = Gtk.Button(label=title)
            b.connect('clicked', lambda _, mode=n: self.send('mode', mode))
            line.append(b)
            self.buttons.append(b)
        self.message = label(controls)
        label(main, 'Sluiten stopt de verwarming niet. Controleer de apparaatstatus in de widget.')
        main.append(Gtk.LinkButton(uri='https://github.com/firsttris/reactive-volcano-app',
                                    label='Reactive Volcano App by Tristan Teufel'))
        self.link = None
        self.data = {}
        self.source.connect('notify::selected', self.switch)
        self.switch()
        # GTK 4.14 excludes an automatic, non-overlay scrollbar from the
        # minimum width with NEVER. Leave room even if overlays are disabled later.
        horizontal = Gtk.Orientation.HORIZONTAL
        content_width = main.measure(horizontal, -1)[0]
        bar_width = scroll.get_vscrollbar().measure(horizontal, -1)[0]
        scroll.set_size_request(content_width + bar_width, -1)
        self.spin.connect('value-changed', lambda *_: self.enable_controls())
        self.timer = GLib.timeout_add(50, self.tick)
        self.connect('close-request', self.close_window)

    def switch(self, *_):
        if self.link:
            self.link.stop()
            self.link = None
        self.mode = self.source.get_selected()
        self.message.set_text('')
        self.hints.get_pages().select_item(self.mode, True)
        self.data = {}
        self.update(DEMO.copy() if not self.mode else {})
        if self.mode:
            try:
                self.link = Link(self.mode == 1, self.update)
            except GLib.Error:
                self.message.set_text('D-Bus is niet bereikbaar. Kies opnieuw een bron.')

    def update(self, data):
        previous = self.data
        self.data = data
        self.last = time.monotonic()
        base = data.get('target_temperature_c')
        if base != previous.get('target_temperature_c') or not data:
            self.spin.set_value(base or 40)
        if base is None:
            self.spin.set_text('')
        mode = data.get('heater_mode')
        target = effective_target(data)
        self.target.set_text('—' if target is None else f'{target:g}°')
        self.badge.set_text(['DEMO  ·  SIMULATIE', 'BLUEZ  ·  ALLEEN LEZEN', 'GNOME  ·  GEDEELD'][self.mode]
                            if data else 'GEEN ACTUELE STATUS')
        status = 'Onbekend' if mode is None else ['Uit', 'Verwarming', 'Boost', 'Superboost'][mode]
        if mode:
            status += {True: ' · Bereikt', False: ' · Opwarmen'}.get(data.get('setpoint_reached'), '')
        self.state.set_text(status)
        battery = data.get('battery_percent')
        power = '—' if battery is None else f'{battery}%' + (' · Laden' if data.get('charging') else '')
        self.metrics[0].set_text('Accu   ' + power)
        self.metrics[1].set_text('Basisdoel   ' + temp(base))
        self.metrics[2].set_text('Gemeten   ' + temp(data.get('current_temperature_c')))
        if self.mode == 2:
            self.message.set_text('Open de widget en controleer het verzoek binnen 20 seconden.'
                                  if data and not data.get('token') else
                                  'Wacht op de widget of controleer de verbinding.' if not data else
                                  'Knoppen sturen een voorstel. Alleen Uitvoeren in de widget past dit toe.')
        self.enable_controls()
        self.ring.queue_draw()

    def enable_controls(self):
        enabled = self.mode == 0 or bool(self.data.get('token'))
        self.spin.set_visible(self.data.get('target_temperature_c') is not None)
        self.spin.set_sensitive(enabled)
        target = effective_target(self.data, target_temperature_c=self.spin.get_value_as_int())
        self.apply.set_sensitive(enabled and target is not None and target <= 210)
        for mode, b in enumerate(self.buttons):
            goal = effective_target(self.data, heater_mode=mode)
            b.set_sensitive(enabled and (mode == 0 or (self.data.get('heater_mode') is not None
                            and goal is not None and goal <= 210)))

    def apply_target(self, *_):
        self.spin.update()
        if self.apply.get_sensitive():
            self.send('target', self.spin.get_value_as_int())

    def send(self, kind, value):
        if self.mode == 0:
            key = 'heater_mode' if kind == 'mode' else 'target_temperature_c'
            self.update({**self.data, key: value})
        elif self.mode == 2 and self.link and self.data.get('token') and time.monotonic() - self.last < 1.5:
            token = self.data.pop('token')
            self.enable_controls()
            self.link.propose(token, kind, value, lambda ok: self.message.set_text(
                'Bevestig in de widget.' if ok else 'Geen bevestiging. Controleer de widget.'))

    def tick(self):
        if self.mode and self.data and time.monotonic() - self.last > (2.5 if self.mode == 1 else 1.5):
            self.update({})
        if self.data.get('heater_mode') and self.data.get('setpoint_reached') is False and self.get_mapped() and self.get_settings().get_property('gtk-enable-animations'):
            self.ring.queue_draw()
        return True

    def draw(self, _, cr, width, height):
        cr.translate(width / 2, height / 2 + 12)
        radius = min(width, height) / 2 - 28
        start = math.pi * .75
        cr.set_line_cap(1)
        def arc(size, color, alpha, fraction):
            cr.set_source_rgba(*color, alpha)
            cr.set_line_width(size)
            cr.arc(0, 0, radius, start, start + math.pi * 1.5 * fraction)
            cr.stroke()
        arc(9, (.20, .21, .24), 1, 1)
        target = effective_target(self.data)
        if target is None:
            return
        fraction = min(1, max(.01, (target - 40) / 170))
        mode = self.data['heater_mode']
        color = COLORS[mode]
        if mode:
            pulse = .65
            if self.data.get('setpoint_reached') is False and self.get_settings().get_property('gtk-enable-animations'):
                pulse += .35 * math.sin(time.monotonic() * 4)
            for size in range(40, 10, -2):
                arc(size, color, pulse * (44 - size) / 180, fraction)
        arc(9, color, 1, fraction)
        arc(2, (1, 1, 1), .55, fraction)

    def close_window(self, *_):
        if self.timer:
            GLib.source_remove(self.timer)
            self.timer = 0
            Gtk.StyleContext.remove_provider_for_display(self.get_display(), self.css)
        if self.link:
            self.link.stop()
            self.link = None
        return False


if __name__ == '__main__':
    app = Gtk.Application(application_id='io.github.xenophon81.VeazyDesktop')
    app.connect('activate', lambda a: (a.get_active_window() or Window(a)).present())
    app.run()
