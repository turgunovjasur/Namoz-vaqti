import importlib
import json

import pytest


def test_hadith_extraction_excludes_front_matter_and_keeps_cross_page_attribution():
    from book_corpus import extract_passages

    passages = extract_passages([
        "Muallif va kitob.\nMuqaddima.\n1-BOB\nBobga kirish oyatlari.\n"
        "1/1. Umar (r.a.) rivoyat qiladilar. Hadisning boshi",
        "va uning davomi.\nImom Buxoriy va Muslim rivoyatlari.\n"
        "2-BOB\nKeyingi bobga kirish. 2/1. Oisha (r.a.) rivoyat qiladilar.\n"
        "To‘liq hadis. Imom Muslim rivoyati.\n3-BOB\nRaqamsiz bob.",
    ], structure="hadith")
    assert [(p.reference, p.text, p.page_start, p.page_end) for p in passages] == [
        ("1/1", "Umar (r.a.) rivoyat qiladilar. Hadisning boshi va uning davomi. "
         "Imom Buxoriy va Muslim rivoyatlari.", 1, 2),
        ("2/1", "Oisha (r.a.) rivoyat qiladilar. To‘liq hadis. Imom Muslim rivoyati.", 2, 2),
    ]


def test_hadith_explicit_ending_preserves_final_attribution():
    from book_corpus import extract_passages

    passages = extract_passages([
        "1/1. To‘liq hadis. Imom Muslim rivoyati.\nYakun\nMuallifning so‘ngso‘zi."
    ], structure="hadith", end_before="Yakun\nMuallifning so‘ngso‘zi.")
    assert [p.text for p in passages] == ["To‘liq hadis. Imom Muslim rivoyati."]
    with pytest.raises(ValueError, match="ending"):
        extract_passages(["1/1. Matn."], structure="hadith", end_before="Yakun")


def test_hadith_mode_rejects_unnumbered_book():
    from book_corpus import extract_passages

    with pytest.raises(ValueError, match="No numbered"):
        extract_passages(["Faqat muqaddima."], structure="hadith")


def test_repeated_attribution_at_page_edge_is_not_a_footer():
    from book_corpus import extract_passages

    passages = extract_passages([
        "1/1. Birinchi hadis.\nImom Muslim rivoyati.",
        "2/2. Ikkinchi hadis.\nImom Muslim rivoyati.",
    ], structure="hadith")
    assert [p.text for p in passages] == [
        "Birinchi hadis. Imom Muslim rivoyati.", "Ikkinchi hadis. Imom Muslim rivoyati."
    ]


def test_numbered_book_extraction_preserves_cross_page_passage_and_stops_at_chapter():
    module = importlib.import_module("book_corpus")
    passages = module.extract_passages(
        [
            "Kitob sarlavhasi\n1-BOB\nBob izohi\n1/1. Birinchi parcha davom etadi",
            "Kitob sarlavhasi\nva shu yerda tugaydi.\n2/2. Ikkinchi to‘liq parcha.\n"
            "2-BOB\nYangi bob izohi",
        ],
    )
    assert passages[0].text == "1-BOB Bob izohi Birinchi parcha davom etadi va shu yerda tugaydi."
    assert passages[0].page_start == 1
    assert passages[0].page_end == 2
    assert passages[1].text == "Ikkinchi to‘liq parcha."
    assert passages[1].reference == "2/2"
    assert passages[2].text == "2-BOB Yangi bob izohi"


def test_other_book_without_hadith_numbers_uses_complete_paragraphs():
    module = importlib.import_module("book_corpus")
    passages = module.extract_passages(
        ["Birinchi nasihat.\n\nIkkinchi nasihat."]
    )
    assert [p.text for p in passages] == ["Birinchi nasihat.", "Ikkinchi nasihat."]


def test_unnumbered_paragraph_continues_across_pages_without_cutting():
    module = importlib.import_module("book_corpus")
    passages = module.extract_passages(
        [
            "Birinchi sahifada boshlangan",
            "nasihat ikkinchi sahifada tugaydi.\n\nKeyingi to‘liq nasihat.",
        ],
    )
    assert len(passages) == 2
    assert passages[0].text == "Birinchi sahifada boshlangan nasihat ikkinchi sahifada tugaydi."
    assert (passages[0].page_start, passages[0].page_end) == (1, 2)


def test_long_cross_page_paragraph_is_retained_whole():
    module = importlib.import_module("book_corpus")
    passages = module.extract_passages(["a" * 901, "Tugashi.\n\nKeyingi nasihat."])
    assert [p.text for p in passages] == ["a" * 901 + " Tugashi.", "Keyingi nasihat."]
    assert (passages[0].page_start, passages[0].page_end) == (1, 2)


def test_numbered_footer_never_enters_source_passages():
    module = importlib.import_module("book_corpus")
    passages = module.extract_passages(
        [
            "1/1. Birinchi nasihat.\nKutubxona 1",
            "2/2. Ikkinchi nasihat.\nKutubxona 2",
        ],
    )
    assert passages[0].text == "Birinchi nasihat."
    assert passages[1].text == "Ikkinchi nasihat."



def test_numbered_entries_with_missing_period_or_inline_start_are_separate():
    module = importlib.import_module("book_corpus")
    passages = module.extract_passages([
        "Muqaddima.\n1-BOB\nBob kirishi. 79/6 Birinchi nasihat.\n"
        "80/7 . Ikkinchi nasihat.\n81/8. Uchinchi nasihat."
    ])
    assert [(p.reference, p.text) for p in passages] == [
        ("", "Muqaddima."),
        ("79/6", "1-BOB Bob kirishi. Birinchi nasihat."),
        ("80/7", "Ikkinchi nasihat."),
        ("81/8", "Uchinchi nasihat."),
    ]


def test_repeated_header_text_is_preserved_when_it_occurs_inside_body():
    module = importlib.import_module("book_corpus")
    passages = module.extract_passages([
        "Kitob nomi\n1/1. Asl matn.\nKitob nomi\nDavomi.\nKutubxona 1",
        "Kitob nomi\n2/2. Yana matn.\nKutubxona 2",
    ])
    assert passages[0].text == "Asl matn. Kitob nomi Davomi."


def test_another_book_can_use_its_own_numbering_rule():
    module = importlib.import_module("book_corpus")
    passages = module.extract_passages([
        "Kirish\nHikmat 1: Birinchi.\nHikmat 2: Ikkinchi."
    ], structure="numbered", entry_pattern=r"^Hikmat (?P<reference>\d+):\s*(?P<text>.*)")
    assert [(p.reference, p.text) for p in passages] == [
        ("", "Kirish"), ("1", "Birinchi."), ("2", "Ikkinchi.")
    ]


def test_long_passage_survives_storage_and_formatting(tmp_path):
    module = importlib.import_module("book_corpus")
    text = "Uzun asl matn. " * 1000 + "OXIRI."
    path = write_book(tmp_path, passages=[{
        "id": "long", "text": text, "page_start": 1, "page_end": 5, "reference": "1/1"
    }])
    book = module.BookCorpus.load(path)
    assert book.passages[0].text == text
    assert book.format_passage(book.passages[0]).startswith(text + "\n\nManba:")

def write_book(tmp_path, *, title="Boshqa kitob", passages=None):
    path = tmp_path / "book.json"
    path.write_text(
        json.dumps(
            {
                "title": title,
                "author": "Muallif",
                "translator": "Tarjimon",
                "passages": passages
                or [
                    {
                        "id": "p1",
                        "text": "Kitobdagi asl nasihat.",
                        "page_start": 12,
                        "page_end": 13,
                        "reference": "7/2",
                    },
                    {
                        "id": "p2",
                        "text": "Kitobdagi ikkinchi nasihat.",
                        "page_start": 20,
                        "page_end": 20,
                        "reference": "9/1",
                    },
                ],
            },
            ensure_ascii=False,
        ),
        encoding="utf-8",
    )
    return path
