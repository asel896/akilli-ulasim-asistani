from durak_eslestirme import eslestirme_metni


def yer_duraklarini_sec(konum, adaylar, yakinlari_kullan=False):
    if yakinlari_kullan:
        return adaylar

    if konum.get("cozum_turu") == "durak_eslesmesi":
        return adaylar

    koordinat = konum.get("adres_koordinati") or {}

    if koordinat.get("kaynak") == "cihaz_konumu":
        return adaylar

    ad = eslestirme_metni(konum.get("anlasilan_yer"))
    if not ad:
        return []

    eslesenler = []

    for durak in adaylar:
        durak_adi = eslestirme_metni(durak.get("durak_adi"))
        kalan = durak_adi.removeprefix(ad).strip()

        if (
            durak_adi == ad
            or (
                durak_adi.startswith(ad + " ")
                and kalan
                and all(
                    kelime == "ana" or kelime.isdigit()
                    for kelime in kalan.split()
                )
            )
        ):
            eslesenler.append(durak)

    if eslesenler:
        return eslesenler

    return [
        durak
        for durak in adaylar
        if durak.get("alan_icinde") is True
    ]

def binis_adaylarini_isaretle(konum, adaylar):
    koordinat = konum.get("adres_koordinati") or {}

    if (
        konum.get("cozum_turu") == "durak_eslesmesi"
        or koordinat.get("kaynak") == "cihaz_konumu"
    ):
        return adaylar

    ad = eslestirme_metni(konum.get("anlasilan_yer"))

    if not ad:
        return adaylar

    eslesen_kodlar = set()

    for durak in adaylar:
        durak_adi = eslestirme_metni(durak.get("durak_adi"))
        kalan = durak_adi.removeprefix(ad).strip()

        if (
            durak_adi == ad
            or (
                durak_adi.startswith(ad + " ")
                and kalan
                and all(
                    kelime == "ana" or kelime.isdigit()
                    for kelime in kalan.split()
                )
            )
        ):
            eslesen_kodlar.add(str(durak["durak_kodu"]))

    if not eslesen_kodlar:
        return adaylar

    return [
        {
            **durak,
            "baska_binis_duragi": (
                str(durak["durak_kodu"]) not in eslesen_kodlar
            ),
        }
        for durak in adaylar
    ]