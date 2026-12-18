import unittest

from main import greet, main


class MainTest(unittest.TestCase):
    def test_greet(self):
        self.assertEqual(greet("hack"), "Hello, hack!")

    def test_main_exit_code(self):
        self.assertEqual(main(["world"]), 0)


if __name__ == "__main__":
    unittest.main()
