# GUIDE: Automatic tests for source store. Run with: python -m unittest discover -s . -p "test_*.py" (in ai_service).
# TAGALOG: Awtomatikong test para sa source store. Tinitiyak na tama pa rin ang code.

import unittest

from services.ocr.source_store import SourceImageStore, is_valid_name


class FakeClock:
    def __init__(self):
        self.now = 0.0

    def __call__(self):
        return self.now


class SourceImageStoreTests(unittest.TestCase):
    def test_a_stored_image_comes_back_under_its_name(self):
        store = SourceImageStore()
        name = store.put(b"jpeg")

        self.assertTrue(is_valid_name(name))
        self.assertEqual(store.get(name), b"jpeg")

    def test_names_are_random(self):
        store = SourceImageStore()
        self.assertNotEqual(store.put(b"a"), store.put(b"a"))

    def test_discarded_and_unknown_names_return_nothing(self):
        store = SourceImageStore()
        name = store.put(b"jpeg")
        store.discard(name)

        self.assertIsNone(store.get(name))
        self.assertIsNone(store.get("x" * 43 + ".jpg"))

    def test_an_image_expires(self):
        clock = FakeClock()
        store = SourceImageStore(ttl_seconds=180.0, clock=clock)
        name = store.put(b"jpeg")

        clock.now = 179.0
        self.assertEqual(store.get(name), b"jpeg")
        clock.now = 180.0
        self.assertIsNone(store.get(name))

    def test_memory_is_bounded_and_the_oldest_goes_first(self):
        clock = FakeClock()
        store = SourceImageStore(max_items=2, clock=clock)
        first = store.put(b"1")
        clock.now = 1.0
        second = store.put(b"2")
        clock.now = 2.0
        third = store.put(b"3")

        self.assertIsNone(store.get(first))
        self.assertEqual(store.get(second), b"2")
        self.assertEqual(store.get(third), b"3")
        self.assertEqual(len(store), 2)

    def test_only_well_formed_names_are_valid(self):
        good = "A" * 42 + "_" + ".jpg"

        self.assertTrue(is_valid_name(good))
        self.assertFalse(is_valid_name("A" * 43 + ".png"))
        self.assertFalse(is_valid_name("A" * 42 + ".jpg"))
        self.assertFalse(is_valid_name("../" + "A" * 40 + ".jpg"))
        self.assertFalse(is_valid_name("A" * 42 + "é.jpg"))


if __name__ == "__main__":
    unittest.main()
