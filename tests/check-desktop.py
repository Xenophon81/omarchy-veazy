# SPDX-License-Identifier: AGPL-3.0-only
"""GTK layout and lifecycle test with both data providers replaced."""
import json
import os
from pathlib import Path
import sys
import traceback
root = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(root / 'backend'), str(root / 'platforms/desktop')]
import app
from app import Gtk, GLib
from link import parse_status, select, DEVICE, CHAR, SERVICE, SERVICE_UUID, CONTROL_UUID

status = dict(app.DEMO, token='abc', current_temperature_c=None)
assert parse_status('{}') == {}
assert parse_status(json.dumps(status)) == status
assert parse_status(json.dumps(dict(status, token='', heater_mode=None)))['token'] == ''
for invalid in [[], None, {'token': 'incomplete'}, dict(status, token=1), dict(status, heater_mode=9),
                dict(status, battery_percent=True), dict(status, charging=1),
                dict(status, current_temperature_c=float('nan')), dict(status, token='x' * 4097)]:
    try:
        parse_status(json.dumps(invalid))
    except ValueError:
        continue
    raise AssertionError('Malformed desktop status accepted')

objects = {'d': {DEVICE: {'Connected': True, 'Name': 'S&B VZ test'}},
           's': {SERVICE: {'Device': 'd', 'UUID': SERVICE_UUID}},
           'c': {CHAR: {'Service': 's', 'UUID': CONTROL_UUID, 'Notifying': True}}}
assert select(objects) == ('d', 'c')
assert not select({**objects, 'other': objects['d']})
calls = []


class FakeLink:
    def __init__(self, passive, update):
        self.passive = passive
        self.stopped = False

    def stop(self):
        assert not self.stopped
        self.stopped = True

    def propose(self, token, kind, value, done):
        assert not self.passive
        calls.append((kind, value))
        done(True)


app.Link = FakeLink
application = Gtk.Application(application_id='io.github.xenophon81.VeazyTest')
success = False


def layout(w, name, *, short=False):
    scroll = w.get_child()
    main = scroll.get_child().get_child()
    v, h = scroll.get_vadjustment(), scroll.get_hadjustment()
    minimum, natural, *_ = main.measure(Gtk.Orientation.VERTICAL, int(h.get_page_size()))
    monitor = w.get_display().get_monitor_at_surface(w.get_surface()).get_geometry()
    print('GTK_LAYOUT', name, 'window', w.get_width(), w.get_height(), 'min/nat', minimum, natural,
          'vertical', v.get_upper(), v.get_page_size(), 'horizontal', h.get_upper(), h.get_page_size())
    assert h.get_upper() == h.get_page_size() > 0
    assert not scroll.get_hscrollbar().get_mapped()
    assert v.get_upper() >= minimum and v.get_page_size() > 0
    overflow = v.get_upper() > v.get_page_size()
    assert overflow == (minimum > v.get_page_size())
    if short:
        assert overflow and scroll.get_vscrollbar().get_mapped()
    elif monitor.height >= 1080:
        assert not overflow
    assert w.get_width() <= monitor.width and w.get_height() <= monitor.height


def steps(w):
    layout(w, 'demo')
    w.buttons[3].emit('clicked')
    assert w.target.get_text() == '200°'
    w.spin.set_value(200)
    assert not w.apply.get_sensitive()
    w.source.set_selected(1)
    assert not w.data and not w.apply.get_sensitive()
    passive = w.link
    w.update(app.DEMO.copy())
    yield
    layout(w, 'passive')
    assert not w.buttons[0].get_sensitive()
    w.last -= 4
    w.tick()
    assert '82' not in w.metrics[0].get_text()
    w.source.set_selected(2)
    assert passive.stopped
    w.update(status.copy())
    yield
    layout(w, 'shared')
    w.buttons[1].emit('clicked')
    w.buttons[2].emit('clicked')
    assert calls == [('mode', 1)]
    assert w.data['heater_mode'] == 1
    w.set_default_size(540, 480)
    yield
    layout(w, 'small', short=True)
    scroll = w.get_child()
    scroll.set_overlay_scrolling(False)
    yield
    layout(w, 'small-classic', short=True)
    assert scroll.get_hadjustment().get_page_size() < scroll.get_width()
    v = scroll.get_vadjustment()
    v.set_value(v.get_upper() - v.get_page_size())
    yield
    last = scroll.get_child().get_child().get_last_child()
    ok, bounds = last.compute_bounds(scroll)
    assert ok and bounds.get_y() >= 0 and bounds.get_y() + bounds.get_height() <= scroll.get_height() + 1
    w.set_default_size(920, 900)
    yield
    layout(w, 'large')
    link = w.link
    timer = w.timer
    w.close()
    assert link.stopped and not w.timer and not GLib.MainContext.default().find_source_by_id(timer)
    w.close_window()
    other = app.Window(application)
    other.present()
    yield
    layout(other, 'reopened')
    other.close()


def activate(a):
    if 'VEAZY_TEST_TEXT_SCALE' in os.environ:
        dpi = round(96 * 1024 * float(os.environ['VEAZY_TEST_TEXT_SCALE']))
        Gtk.Settings.get_default().set_property('gtk-xft-dpi', dpi)
        print('GTK_XFT_DPI', Gtk.Settings.get_default().get_property('gtk-xft-dpi'))
    w = app.Window(a)
    w.present()
    test = steps(w)

    def advance():
        global success
        try:
            next(test)
            return GLib.SOURCE_CONTINUE
        except StopIteration:
            success = True
        except Exception:
            traceback.print_exc()
        if not success:
            w.close()
        a.quit()
        return GLib.SOURCE_REMOVE

    GLib.timeout_add(350, advance)


application.connect('activate', activate)
application.run()
assert success
print('GTK_OK')
