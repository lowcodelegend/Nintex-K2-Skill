import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]/"benchmark"))
from pages import pages


def build(folder, new_link=False, menu=False):
    rules = [{"source": "Init"}]+([{"source": "btnNew", "navigate": "T.New"}] if new_link else [])
    form = lambda name, views, flow: dict(name=name, views=views, commandFlow=flow)
    app = dict(views=[dict(name="T.Entry", smartObject="T_Job"), dict(name="T.Areas", smartObject="T_Area", methods=["Create", "Save"])], forms=[
        form("T.Home", [], dict(rules=rules)),
        form("T.New", ["T.Entry"], dict(rules=[{"source": "btnAdd", "steps": [{"view": "T.Entry", "method": "Create"}]}])),
        form("T.Lists", ["T.Areas"], dict(rules=[])), form("T.Review", [], dict(task=True, rules=[]))])
    Path(folder, "forms.json").write_text(json.dumps(dict(application=app)))
    Path(folder, "data.json").write_text(json.dumps(dict(smartObjects=[dict(systemName=n) for n in ("T_Job", "T_Area", "T_Limit")])))
    if menu:
        Path(folder, "menu.js").write_text("const menu=['/Form/T.Home/','/Form/T.New/','/Form/T.Lists/']")


class PagesTest(unittest.TestCase):
    def look(self, **options):
        with tempfile.TemporaryDirectory() as folder:
            build(folder, **options)
            return pages(folder)

    def test_a_page_without_a_link_is_lost_and_so_are_its_lists(self):
        found = self.look(new_link=True)
        self.assertEqual((found["first"], found["lost"], found["fixed"], found["hidden"]), ("T.Home", ["T.Lists"], ["T_Limit"], ["T_Area"]))

    def test_task_forms_never_count_as_lost(self):
        self.assertEqual(len(self.look()["lost"]), 2)

    def test_a_menu_script_links_every_page(self):
        found = self.look(menu=True)
        self.assertEqual((found["lost"], found["hidden"]), ([], []))

    def test_a_folder_without_forms_gives_nothing(self):
        with tempfile.TemporaryDirectory() as folder:
            self.assertIsNone(pages(folder))


if __name__ == "__main__":
    unittest.main()
