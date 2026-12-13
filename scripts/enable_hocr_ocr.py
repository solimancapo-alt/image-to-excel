from pathlib import Path
import re

pubspec = Path("pubspec.yaml")
if not pubspec.is_file():
    raise SystemExit("pubspec.yaml was not found after extracting the source ZIP.")

source = pubspec.read_text(encoding="utf-8")
lines = source.splitlines()
matches = [
    index for index, line in enumerate(lines)
    if re.match(r"^[ \t]+tesseract_ocr[ \t]*:", line)
]
if len(matches) != 1:
    raise SystemExit(
        "Expected exactly one tesseract_ocr dependency; "
        f"found {len(matches)}. Refusing to guess the dependency layout."
    )

index = matches[0]
indent = re.match(r"^([ \t]+)", lines[index]).group(1)
lines[index:index + 1] = [
    f"{indent}tesseract_ocr:",
    f"{indent}  git:",
    f"{indent}    url: https://github.com/arrrrny/tesseract_ocr.git",
    f"{indent}    ref: 275a7f8b26ddef455a9e65df8f63cbfa7a44bbff",
]

pubspec.write_text("\n".join(lines) + "\n", encoding="utf-8")
print("Pinned tesseract_ocr to the verified hOCR-capable Git commit.")
