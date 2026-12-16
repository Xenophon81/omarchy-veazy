# SPDX-License-Identifier: AGPL-3.0-only
"""GTK smoke test with both data providers replaced."""
from pathlib import Path
import sys
import traceback
root = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(root / 'backend'), str(root / 'platforms/desktop')]
import app
from app import Gtk, GLib
from link import select, DEVICE, CHAR, SERVICE, SERVICE_UUID, CONTROL_UUID

objects = {'d': {DEVICE: {'Connected': True, 'Name': 'S&B VZ test'}},
           's': {SERVICE: {'Device': 'd', 'UUID': SERVICE_UUID}},
           'c': {CHAR: {'Service': 's', 'UUID': CONTROL_UUID, 'Notifying': True}}}
assert select(objects) == ('d', 'c')
assert not select({**objects, 'other': objects['d']})
calls = []


class FakeLink:
    def __init__(self, passive, update):
        self.passive = passive

    def stop(self):
        pass

    def propose(self, token, kind, value, done):
        assert not self.passive
        calls.append((kind, value))
        done(True)


app.Link = FakeLink
application = Gtk.Application(application_id='io.github.xenophon81.VeazyTest')
success = False


def check(w):
    global success
    try:
        w.buttons[3].emit('clicked')
        assert w.target.get_text() == '200°'
        w.spin.set_value(200)
        assert not w.apply.get_sensitive()
        w.source.set_selected(1)
        assert not w.data and not w.apply.get_sensitive()
        w.update(app.DEMO.copy())
        assert not w.buttons[0].get_sensitive()
        w.last -= 4
        w.tick()
        assert '82' not in w.metrics[0].get_text()
        w.source.set_selected(2)
        w.update(dict(app.DEMO, token='abc'))
        w.buttons[1].emit('clicked')
        w.buttons[2].emit('clicked')
        assert calls == [('mode', 1)]
        assert w.data['heater_mode'] == 1
        success = True
    except Exception:
        traceback.print_exc()
    finally:
        w.close()
        application.quit()


def activate(a):
    w = app.Window(a)
    w.present()
    GLib.timeout_add(500, check, w)


application.connect('activate', activate)
application.run()
assert success
print('GTK_OK')
