import unittest
from pathlib import Path

from src.policy import conversion_command, safe_name


class PolicyTests(unittest.TestCase):
    def test_safe_name_discards_paths_and_unsafe_characters(self) -> None:
        self.assertEqual(safe_name("../../private report.docx"), "private_report.docx")

    def test_conversion_command_uses_headless_pdf_output(self) -> None:
        command = conversion_command(Path("/tmp/source.docx"), Path("/tmp/output"))
        self.assertIn("--headless", command)
        self.assertEqual(command[command.index("--convert-to") + 1], "pdf")


if __name__ == "__main__":
    unittest.main()
