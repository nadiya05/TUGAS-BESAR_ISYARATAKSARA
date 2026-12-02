import unittest
from pathlib import Path

from word_predictor import load_dictionary, predict_words


class WordPredictorTest(unittest.TestCase):
    def test_sub_anagram_and_rank(self):
        dictionary = [("BAJU", 10), ("BUKA", 8), ("AKU", 20), ("KAKI", 5)]
        ranked = predict_words(list("BJKAU"), {c: .9 for c in "BJKAU"}, dictionary)
        words = [item["word"] for item in ranked]
        self.assertIn("BAJU", words)
        self.assertIn("BUKA", words)
        self.assertIn("AKU", words)
        self.assertNotIn("KAKI", words)

    def test_dictionary_load_and_empty(self):
        dictionary = load_dictionary(Path(__file__).with_name("kamus_indonesia.json"))
        self.assertIn("BAJU", [word for word, _ in dictionary])
        self.assertEqual([], predict_words([], {}, dictionary))

    def test_normalized_wordfreq_c2_is_used_without_rescaling(self):
        ranked = predict_words(list("AKU"), {}, [("AKU", 0.25), ("KAU", 1.0)])
        by_word = {row["word"]: row["c2"] for row in ranked}
        self.assertEqual(0.25, by_word["AKU"])
        self.assertEqual(1.0, by_word["KAU"])


if __name__ == "__main__":
    unittest.main()
