import unittest

from store import Store


class StoreTest(unittest.TestCase):
    def test_add_and_list(self):
        s = Store()
        item = s.add("first")
        self.assertEqual(item["id"], 1)
        self.assertEqual(s.list()[0]["title"], "first")

    def test_ids_increment(self):
        s = Store()
        s.add("a")
        self.assertEqual(s.add("b")["id"], 2)

    def test_reset(self):
        s = Store()
        s.add("a")
        s.reset()
        self.assertEqual(s.list(), [])


if __name__ == "__main__":
    unittest.main()
