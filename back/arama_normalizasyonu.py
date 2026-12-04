import re
import unicodedata


BIRLER = (
    "", "bir", "iki", "uc", "dort", "bes",
    "alti", "yedi", "sekiz", "dokuz",
)

ONLAR = (
    "", "on", "yirmi", "otuz", "kirk", "elli",
    "altmis", "yetmis", "seksen", "doksan",
)

SIRALAR = {
    "bir": "birinci",
    "iki": "ikinci",
    "uc": "ucuncu",
    "dort": "dorduncu",
    "bes": "besinci",
    "alti": "altinci",
    "yedi": "yedinci",
    "sekiz": "sekizinci",
    "dokuz": "dokuzuncu",
    "on": "onuncu",
    "yirmi": "yirminci",
    "otuz": "otuzuncu",
    "kirk": "kirkinci",
    "elli": "ellinci",
    "altmis": "altmisinci",
    "yetmis": "yetmisinci",
    "seksen": "sekseninci",
    "doksan": "doksaninci",
    "yuz": "yuzuncu",
}


def _sozluk():
    sonuc = {}

    for sayi in range(1, 1000):
        parcalar = []
        yuz, kalan = divmod(sayi, 100)

        if yuz:
            if yuz > 1:
                parcalar.append(BIRLER[yuz])
            parcalar.append("yuz")

        on, bir = divmod(kalan, 10)

        if on:
            parcalar.append(ONLAR[on])
        if bir:
            parcalar.append(BIRLER[bir])

        parcalar[-1] = SIRALAR[parcalar[-1]]
        sonuc[" ".join(parcalar)] = str(sayi)

    return sonuc


SIRA_SAYILARI = _sozluk()

SIRA_DESENI = re.compile(
    r"\b(?:"
    + "|".join(
        re.escape(ad)
        for ad in sorted(SIRA_SAYILARI, key=len, reverse=True)
    )
    + r")\b"
)


def sayi_yazimini_birlestir(metin):
    metin = str(metin or "").casefold().replace("ı", "i")
    metin = unicodedata.normalize("NFKD", metin)
    metin = "".join(
        c for c in metin
        if not unicodedata.combining(c)
    )
    metin = re.sub(r"[^a-z0-9]+", " ", metin)
    metin = " ".join(metin.split())

    metin = SIRA_DESENI.sub(
        lambda eslesme: SIRA_SAYILARI[eslesme.group()],
        metin,
    )

    return re.sub(
        r"\b(\d+)\s+(?:inci|nci|uncu|ncu)\b",
        r"\1",
        metin,
    )