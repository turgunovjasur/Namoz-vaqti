"""Build the iOS chapter index for the 1991 Uzbek edition from its verified PDF."""
import hashlib
import json
import re
from pathlib import Path

import pdfplumber


ROOT = Path(__file__).resolve().parents[1]
BOOKS = ROOT / "shared/yordamchi_content/books/NasihatBooks"
INDEX = ROOT / "ios/Qori/Resources/bukhari-chapters.json"
CHAPTER = re.compile(r"^\d+\s*[-–.]?\s*bob\b", re.IGNORECASE)


def read_lines(pdf):
    rows = []
    with pdfplumber.open(pdf) as document:
        for number, page in enumerate(document.pages, 1):
            for line in page.crop((20, 48, 580, 788)).extract_text_lines():
                font = line["chars"][0]["fontname"].split("+")[-1]
                rows.append((number, line["top"], font, line["text"]))
            page.close()
    return rows


def chapter_ranges(rows):
    starts = [i for i, row in enumerate(rows) if CHAPTER.match(row[3])]
    end = next(i for i, row in enumerate(rows) if row[3].startswith("Online o’qish:"))
    boundaries = list(starts)
    for k, start in enumerate(starts[1:], 1):
        # A new book/section can introduce material before its first numbered bob.
        for i in range(starts[k - 1] + 1, start):
            page, _, font, text = rows[i]
            if (font == "HQPB4" or
                (page == 103 and text.startswith("NAMOZ O’QILADIGAN JOYNING")) or
                (page == 357 and text.startswith("MUHSAR (QAMALDA"))):
                boundaries[k] = i
                break
    for i, start in enumerate(starts):
        stop = boundaries[i + 1] if i + 1 < len(starts) else end
        body = start + 1
        while body < stop and rows[body][2] == "Verdana-Bold":
            if rows[body][0] == rows[body - 1][0] and rows[body][1] - rows[body - 1][1] > 22:
                break
            body += 1
        yield boundaries[i], start, body, stop


def build_index(rows, reports):
    chapters = []
    report_index = 0
    for section, start, body, stop in chapter_ranges(rows):
        heading = " ".join(row[3] for row in rows[start:body])
        prefix = [row for row in rows[section:start] if row[2] != "HQPB4"]
        # Keep a section's introductory text with its first chapter.
        content = prefix + rows[body:stop]
        # Page 141 repeats the following 66-bob heading as a misprinted “bb-bob”.
        content = [r for r in content if not (r[0] == 141 and 674 < r[1] < 691)]
        lines = []
        for i, row in enumerate(content):
            if i:
                prev = content[i - 1]
                paragraph = (row[0] == prev[0] and row[1] - prev[1] > 22) or i == len(prefix)
                lines.append("\n" if paragraph else " ")
            lines.append(row[3])
        formatted = "".join(lines) or heading
        text = formatted.replace("\n", " ")
        parts = []
        pos = 0
        while report_index < len(reports):
            report = reports[report_index]
            if report["page_start"] > rows[stop - 1][0]:
                break
            at = text.find(report["text"], pos)
            if at < 0:
                break
            if gap := formatted[pos:at].strip().replace("\n", "\n\n"):
                parts.append(gap)
            parts.append(report["id"])
            pos = at + len(report["text"])
            report_index += 1
        if tail := formatted[pos:].strip().replace("\n", "\n\n"):
            parts.append(tail)
        chapters.append(dict(chapter=heading, page_start=(prefix or [rows[start]])[0][0],
                             page_end=rows[stop - 1][0], parts=parts))
    if report_index != len(reports):
        raise ValueError(f'Could not place narration {reports[report_index]["id"]} in its chapter')
    return chapters


if __name__ == "__main__":
    book = json.loads((BOOKS / "al_jomi_as_sahih_1.json").read_text())
    pdf = BOOKS / book["source_pdf"]
    if hashlib.sha256(pdf.read_bytes()).hexdigest() != book["source_sha256"]:
        raise ValueError("Unexpected PDF edition")
    chapters = build_index(read_lines(pdf), book["passages"])
    INDEX.write_text(json.dumps(chapters, ensure_ascii=False, indent=2) + "\n")
