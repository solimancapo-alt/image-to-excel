from pathlib import Path
import re

pubspec = Path("pubspec.yaml")
if not pubspec.is_file():
    raise SystemExit("pubspec.yaml was not found after extracting the source ZIP.")

source = pubspec.read_text(encoding="utf-8")
pattern = re.compile(r"(?m)^([ \t]+tesseract_ocr:[ \t]*)(?:\^?[0-9][^\s#]*)([ \t]*(?:#.*)?)$")
source, count = pattern.subn(r"\g<1>^0.6.0\g<2>", source)
if count != 1:
    raise SystemExit(
        "Expected exactly one tesseract_ocr dependency to upgrade; "
        f"found {count}. Refusing to guess the dependency layout."
    )

pubspec.write_text(source, encoding="utf-8")
print("Pinned tesseract_ocr to ^0.6.0 (hOCR output support).")
