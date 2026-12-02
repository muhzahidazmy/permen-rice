"""Workspace preset tests: fake compositor, no real window/workspace changes."""
import importlib.util
import json
from pathlib import Path
import unittest

ROOT=Path(__file__).resolve().parents[1]
SPEC=importlib.util.spec_from_file_location("workflows",ROOT/"scripts/workflows.py")
workflow=importlib.util.module_from_spec(SPEC);SPEC.loader.exec_module(workflow)


class WorkflowTests(unittest.TestCase):
    def fake(self,spaces,windows):
        calls=[]
        def run(argv):
            calls.append(argv)
            if argv[-1]=="workspaces":return json.dumps(spaces)
            if argv[-1]=="windows":return json.dumps(windows)
            return ""
        return run,calls

    def test_uses_empty_workspace(self):
        run,calls=self.fake([dict(idx=1,active_window_id=7),dict(idx=2,active_window_id=None)],[])
        result=workflow.activate("kerja",run,lambda _:True)
        self.assertTrue(result["ok"])
        self.assertEqual(result["launched"],["ghostty","nautilus"])
        self.assertIn(["niri","msg","action","set-workspace-name","--workspace","2","Kerja"],calls)
        self.assertFalse(any("move-window" in " ".join(c) or "close-window" in c for c in calls))

    def test_reuses_named_workspace(self):
        run,calls=self.fake([dict(idx=3,name="Santai",active_window_id=8)],[])
        workflow.activate("santai",run,lambda _:True)
        self.assertFalse(any("set-workspace-name" in c for c in calls))
        self.assertIn(["niri","msg","action","focus-workspace","Santai"],calls)

    def test_existing_apps_not_stolen_or_duplicated(self):
        run,calls=self.fake([dict(idx=2,active_window_id=None)],[dict(app_id="firefox",workspace_id=99)])
        result=workflow.activate("jelajah",run,lambda _:True)
        self.assertEqual(result["skipped"],["firefox"])
        self.assertFalse(any("spawn" in c for c in calls))

    def test_occupied_workspace_not_renamed(self):
        run,calls=self.fake([dict(idx=1,active_window_id=5)],[])
        with self.assertRaises(ValueError):workflow.activate("kerja",run,lambda _:True)
        self.assertFalse(any("action" in c for c in calls))

    def test_missing_app_reported(self):
        run,calls=self.fake([dict(idx=2,active_window_id=None)],[])
        result=workflow.activate("jelajah",run,lambda _:False)
        self.assertEqual(result["skipped"],["firefox"])
        self.assertFalse(any("spawn" in c for c in calls))


if __name__=="__main__":unittest.main()