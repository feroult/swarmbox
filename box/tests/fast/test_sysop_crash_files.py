"""The sysop's files after a crash (G31): synced writes, torn append files, damaged records set aside, never written over."""
import json
import os
import sys
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import sysop_support as ss  # noqa: E402

from swarmbox_sysop import audit, events, history, ipc, sessions  # noqa: E402
from swarmbox_sysop import automations as A  # noqa: E402


class CrashFiles(unittest.TestCase):
    def setUp(self):
        e = ss.Env()
        self.addCleanup(e.cleanup)
        self.pth = e.paths.make()
        self.dir = self.pth.state

    def system_events(self):
        return ipc.read_jsonl(os.path.join(self.dir, "system_events.jsonl"))

    def test_a_record_after_200_nuls_is_read(self):
        p = os.path.join(self.dir, "x.jsonl")
        with open(p, "wb") as f:
            f.write(b'{"seq":1,"t":1,"type":"a"}\n' + b"\0" * 200 + b'{"seq":2,"t":2,"type":"b"}\n')
        self.assertEqual([x["seq"] for x in ipc.read_jsonl(p)], [1, 2])
        self.assertEqual([x["seq"] for x in audit.read(p)], [1, 2])
        self.assertEqual([x["seq"] for x in events.read(p)], [1, 2])

    def test_the_first_append_cuts_a_torn_tail_and_starts_on_its_own_line(self):
        p = os.path.join(self.dir, "x.jsonl")
        with open(p, "wb") as f:
            f.write(b'{"n":1}\n{"n":2}' + b"\0" * 70000)       # a record without its newline, then more NULs than one block read back
        ipc.append_jsonl(p, {"n": 3})
        with open(p, "rb") as f:
            self.assertEqual(f.read(), b'{"n":1}\n{"n":2}\n{"n":3}\n')

    def test_write_json_syncs_the_file_and_its_folder(self):
        synced = []
        real = os.fsync
        with mock.patch("os.fsync", side_effect=lambda fd: (synced.append(os.path.realpath("/proc/self/fd/%d" % fd)), real(fd))):
            ipc.write_json(os.path.join(self.dir, "r.json"), {"a": 1})
        self.assertEqual(len(synced), 2)
        self.assertTrue(os.path.basename(synced[0]).startswith(".tmp-"), synced)      # the data, before the rename
        self.assertEqual(synced[1], os.path.realpath(self.dir))                        # the folder, after it

    def test_a_damaged_automations_file_is_kept_aside_and_its_ids_are_never_reused(self):
        p = A.path(self.pth)
        with open(p, "w") as f:
            f.write('{"seq":7,"items":[{"id":"a7","state":"active","goal":"x"')   # cut by a crash
        A.update(self.pth, lambda d: d.__setitem__("seq", d["seq"] + 1))
        aside = [n for n in os.listdir(self.dir) if n.startswith("automations.json.damaged-")]
        self.assertEqual(len(aside), 1)
        with open(os.path.join(self.dir, aside[0])) as f:
            self.assertIn('"id":"a7"', f.read())
        self.assertEqual(A.load(self.pth)["seq"], 8)
        evs = [x for x in self.system_events() if x.get("kind") == "damaged_file"]
        self.assertEqual([(x["file"], x["kept"]) for x in evs], [("automations.json", aside[0])])

    def test_a_damaged_sessions_or_conversation_file_is_set_aside_once_with_an_event(self):
        for name, read in (("sessions.json", lambda: sessions.load(self.pth)), ("conversation.json", lambda: history.session_id(self.pth))):
            with open(os.path.join(self.dir, name), "w") as f:
                f.write("\0\0\0")
            read()
            read()
            self.assertFalse(os.path.exists(os.path.join(self.dir, name)))
            self.assertEqual(len([n for n in os.listdir(self.dir) if n.startswith(name + ".damaged-")]), 1)
        self.assertEqual([x["file"] for x in self.system_events() if x.get("kind") == "damaged_file"], ["sessions.json", "conversation.json"])


if __name__ == "__main__":
    unittest.main()
