import unittest

import llm


class LlmTest(unittest.TestCase):
    def test_mock_reply_without_key(self):
        original = llm.os.environ.pop("LLM_API_KEY", None)
        try:
            result = llm.chat([{"role": "user", "content": "hello world"}])
            self.assertEqual(result["mode"], "mock")
            self.assertIn("hello world", result["reply"])
        finally:
            if original is not None:
                llm.os.environ["LLM_API_KEY"] = original

    def test_mock_reply_is_deterministic(self):
        msgs = [{"role": "user", "content": "ping"}]
        self.assertEqual(llm.mock_reply(msgs), llm.mock_reply(msgs))


if __name__ == "__main__":
    unittest.main()
