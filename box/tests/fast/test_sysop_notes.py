"""The sysop's notes (notes.py) against what it may find in their folder: a note that is not UTF-8, a folder named x.md, a link where the
temporary file of a write would go. swarmbox-sysop notes | show | rm print one line and exit 1, or list the good notes; never a traceback.
Run with: python3 -W error tests/fast/test_sysop_notes.py
"""
import contextlib
import io
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "support"))
import sysop_support as ss  # noqa: E402

from swarmbox_sysop import cli, notes  # noqa: E402


class Notes(unittest.TestCase):
    def setUp(self):
        self.e = ss.Env()
        self.addCleanup(self.e.cleanup)
        saved = dict(os.environ)
        self.addCleanup(lambda: (os.environ.clear(), os.environ.update(saved)))
        os.environ.update(self.e.env)
        self.pth = self.e.paths.make()
        notes.write(self.pth, "good", "resets at 14:00")
        self.dir = notes.folder(self.pth)
        with open(os.path.join(self.dir, "latin.md"), "wb") as f:
            f.write(b"caf\xe9 \xff\xfe\n")
        os.mkdir(os.path.join(self.dir, "x.md"))

    def cli(self, *args):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = cli.main(["notes"] + list(args))
        return rc, out.getvalue(), err.getvalue()

    def test_the_commands_list_the_good_notes_and_refuse_a_folder_in_one_line(self):
        rc, out, err = self.cli()
        self.assertEqual((rc, err), (0, ""))
        self.assertIn("- good (", out)
        self.assertIn("- latin (", out)              # its bytes replaced, not a traceback
        self.assertNotIn("- x (", out)
        self.assertEqual(self.cli("show", "latin")[0], 0)
        for action in ("show", "rm"):
            with self.subTest(action=action):
                rc, out, err = self.cli(action, "x")
                self.assertEqual((rc, out), (1, ""))
                self.assertEqual(len(err.splitlines()), 1, err)
                self.assertNotIn("Traceback", err)
        self.assertTrue(os.path.isdir(os.path.join(self.dir, "x.md")))

    def test_the_index_names_what_it_skips(self):
        bad = []
        notes.index(self.pth, bad=bad)
        self.assertEqual(bad, ["x.md"])

    def test_a_write_never_follows_a_link_and_leaves_no_temporary_file(self):
        outside = os.path.join(self.e.dir, "outside.txt")
        with open(outside, "w") as f:
            f.write("keep")
        os.symlink(outside, os.path.join(self.dir, "good.md.tmp"))       # where the fixed temporary name of a write used to be
        notes.write(self.pth, "good", "new text")
        with open(outside) as f:
            self.assertEqual(f.read(), "keep")
        self.assertEqual(notes.read(self.pth, "good"), "new text\n")
        with self.assertRaises(notes.NoteError):
            notes.write(self.pth, "x", "over a folder")
        self.assertEqual(sorted(f for f in os.listdir(self.dir) if f.endswith(".tmp") and not f.startswith("good.md")), [])


if __name__ == "__main__":
    unittest.main()
