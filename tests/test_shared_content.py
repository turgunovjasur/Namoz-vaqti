"""Canonical content must survive both source checkouts and installed wheels."""

import hashlib
import json
from importlib.resources import files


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


def test_bukhari_narrations_match_source_pages_in_reading_order():
    from bisect import bisect_right

    import pytest

    pdfplumber = pytest.importorskip("pdfplumber")
    books = files("yordamchi_content").joinpath("books/NasihatBooks")
    corpus = json.loads(books.joinpath("al_jomi_as_sahih_1.json").read_bytes())
    pages = []
    with pdfplumber.open(books.joinpath(corpus["source_pdf"])) as document:
        for page in document.pages:
            # The running title and page number are outside this edition's text area.
            lines = page.crop((20, 48, 580, 788)).extract_text_lines(return_chars=False)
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
