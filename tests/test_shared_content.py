"""Canonical content must survive both source checkouts and installed wheels."""

import hashlib
import json
import re
from pathlib import Path
from importlib.resources import files


CHAPTER_INDEX = Path(__file__).resolve().parents[1] / "ios/Qori/Resources/bukhari-chapters.json"


def test_canonical_content_matches_verified_bytes():
    root = files("yordamchi_content")
    manifest = json.loads(root.joinpath("manifest.json").read_text(encoding="utf-8"))
    for name, digest in manifest.items():
        assert hashlib.sha256(root.joinpath(name).read_bytes()).hexdigest() == digest, name


def test_shared_quran_is_complete():
    root = files("yordamchi_content").joinpath("quran")
    for name in ("quran-uthmani.txt", "quran-simple.txt"):
        rows = [line for line in root.joinpath(name).read_text(encoding="utf-8").splitlines()
                if line and not line.startswith("#")]
        assert len(rows) == 6236
        assert rows[0].startswith("1|1|")
        assert rows[-1].startswith("114|6|")


def test_bukhari_chapter_notes_and_follow_up_dialogue():
    book = files("yordamchi_content").joinpath("books/NasihatBooks/al_jomi_as_sahih_1.json")
    passages = json.loads(book.read_text(encoding="utf-8"))["passages"]
    assert len(passages) == len({p["id"] for p in passages}) == 1917
    faith = [p for p in passages if p["page_start"] == 6
             and p["chapter"] == "1-bob. Iymon kitobi."]
    assert len(faith) == 1
    assert "1.Kalimai shahodat" in faith[0]["text"]
    assert "5.Ramazon" in faith[0]["text"]
    assert "Sahoba Maoz" not in faith[0]["text"]
    garlic = next(p for p in passages if p["id"] == "bux1-169.10")
    assert "xom sarimsoqni" in garlic["text"] and "javob berdim" in garlic["text"]


def test_bukhari_narrations_and_chapters_match_source_pages_in_reading_order():
    from bisect import bisect_right

    import pytest

    pdfplumber = pytest.importorskip("pdfplumber")
    books = files("yordamchi_content").joinpath("books/NasihatBooks")
    corpus = json.loads(books.joinpath("al_jomi_as_sahih_1.json").read_bytes())
    pages = []
    printed_headings = []
    with pdfplumber.open(books.joinpath(corpus["source_pdf"])) as document:
        for page in document.pages:
            # The running title and page number are outside this edition's text area.
            lines = page.crop((20, 48, 580, 788)).extract_text_lines(return_chars=False)
            printed_headings.extend(line["text"] for line in lines if re.match(r"^\d+\s*[-–.]?\s*bob\b", line["text"], re.I))
            pages.append(" ".join(line["text"] for line in lines))
            page.close()
    assert len(pages) == 403
    offsets = [0]
    for page_text in pages:
        offsets.append(offsets[-1] + len(page_text) + 1)
    body = " ".join(pages)
    cursor = 0
    for passage in corpus["passages"]:
        start_page, end_page = passage["page_start"], passage["page_end"]
        start = body.find(passage["text"], max(offsets[start_page - 1], cursor), offsets[end_page])
        assert start >= 0, passage["id"]
        cursor = start + len(passage["text"])
        assert (bisect_right(offsets, start), bisect_right(offsets, cursor - 1)) == (start_page, end_page)
        assert passage["kind"] == "narration" and passage["chapter"]

    chapters = json.loads(CHAPTER_INDEX.read_bytes())
    assert len(chapters) == len(printed_headings)
    reports = {p["id"]: p["text"] for p in corpus["passages"]}
    cursor = 0
    for chapter, printed in zip(chapters, printed_headings):
        assert chapter["chapter"].startswith(printed)
        start, end = offsets[chapter["page_start"] - 1], offsets[chapter["page_end"]]
        assert body.find(chapter["chapter"], start, end) >= 0
        for part in chapter["parts"]:
            for paragraph in reports.get(part, part).split("\n\n"):
                at = body.find(paragraph, max(start, cursor), end)
                assert at >= 0, (printed, paragraph[:60])
                cursor = at + len(paragraph)


def test_bukhari_chapter_index_covers_all_narrations_in_source_order():
    books = files("yordamchi_content").joinpath("books/NasihatBooks")
    reports = json.loads(books.joinpath("al_jomi_as_sahih_1.json").read_bytes())["passages"]
    chapters = json.loads(CHAPTER_INDEX.read_bytes())

    assert len(chapters) == 1262
    assert [r["id"] for r in reports] == [
        part for chapter in chapters for part in chapter["parts"] if part.startswith("bux1-")
    ]
    assert all(re.match(r"^\d+\s*[-–.]?\s*bob\b", c["chapter"], re.I) and c["parts"]
               and 1 <= c["page_start"] <= c["page_end"] <= 403 for c in chapters)
    assert all(a["page_end"] <= b["page_start"] for a, b in zip(chapters, chapters[1:]))
    assert chapters[0]["parts"] == [r["id"] for r in reports[:7]]
    assert chapters[1]["chapter"] == "1-bob. Iymon kitobi."
    assert chapters[-1]["chapter"].startswith("25-bob.") and chapters[-1]["page_end"] == 403
