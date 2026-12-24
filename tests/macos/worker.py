# SPDX-License-Identifier: AGPL-3.0-only
"""Test-only entry point inside a temporary copy of the real Python worker."""

import asyncio
import os
from pathlib import Path

from helpers import FakeTransport
from .ipc import Worker


class FixtureTransport(FakeTransport):
    async def scan(self):
        return [{"id": "30E9A43A-1BAD-4B5E-9E49-5B8E4BCB2B7F", "name": "S&B VZ <test>"}]


class FixtureWorker(Worker):
    silent = False

    def send(self, payload):
        if self.silent:
            return
        super().send(payload)
        if payload.get("event") == "devices":
            # A delayed event from the previous process arrives before the
            # current scan's OK response. It must not clear current results.
            super().send({"session": "expired", "event": "devices", "data": {"devices": []}})

    async def dispatch(self, request):
        self.silent = False
        with Path("requests").open("a") as log:
            print(request["command"], file=log)
        action = Path("fault").read_text() if Path("fault").exists() else ""
        if action and request["command"] == "diagnose":
            if action == "unknown-mode":
                self.controller.transport.mode = 255
            if action == "crash":
                os._exit(7)
            if action == "overlong":
                print("x" * 32769, end="", flush=True)
            if action == "invalid-snapshot":
                self.event("snapshot", self.controller.snapshot() | {"battery_percent": 101})
        self.controller.transport.fail_mutation = action == "ambiguous"
        await super().dispatch(request)
        if action == "silence":
            self.silent = True


worker = FixtureWorker(FixtureTransport())
with Path("sessions").open("a") as log:
    print(worker.session, file=log)
asyncio.run(worker.run())
