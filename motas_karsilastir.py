import argparse
import hashlib
import json
import math
import re
import sys
import time
import unicodedata
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor, as_completed
from threading import Lock
from datetime import datetime, timezone
from difflib import SequenceMatcher
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import quote, urljoin, urlparse
from urllib.request import Request, urlopen


BASE = "https://motas.com.tr"


class Sayfa(HTMLParser):
    def __init__(self):
        super().__init__()
        self.script = False
        self.parcalar = []
        self.linkler = set()

    def handle_starttag(self, etiket, alanlar):
        alanlar = dict(alanlar)
        if etiket == "script":
            self.script = True
        if etiket == "a":
            url = urlparse(urljoin(BASE, alanlar.get("href", "")))
            if url.hostname in ("motas.com.tr", "www.motas.com.tr"):
                if re.fullmatch(r"/ulasim/hatlar/[^/]+", url.path):
                    self.linkler.add(url.path)

    def handle_endtag(self, etiket):
        if etiket == "script":
            self.script = False

    def handle_data(self, metin):
        if self.script:
            self.parcalar.append(metin)


def json_kayitlari(html):
    sayfa = Sayfa()
    sayfa.feed(html)
    parcalar = []
    for metin in sayfa.parcalar:
        metin = metin.strip().rstrip(";").strip()
        if metin.startswith("self.__next_f.push(") and metin.endswith(")"):
            try:
                parca = json.loads(metin[len("self.__next_f.push("):-1])
            except (ValueError, TypeError):
                continue
            if isinstance(parca, list) and len(parca) > 1:
                if parca[0] == 1 and isinstance(parca[1], str):
                    parcalar.append(parca[1])
        elif metin.startswith(("{", "[")):
            try:
                yield json.loads(metin)
            except ValueError:
                pass
    for satir in "".join(parcalar).splitlines():
        if ":" not in satir:
            continue
        try:
            yield json.loads(satir.split(":", 1)[1])
        except ValueError:
            continue


def hat_kayitlari(veri):
    if isinstance(veri, dict):
        if "code" in veri and "departureStops" in veri:
            yield veri
        for deger in veri.values():
            yield from hat_kayitlari(deger)
    elif isinstance(veri, list):
        for deger in veri:
            yield from hat_kayitlari(deger)


def koordinat(lat, lon):
    lat, lon = float(lat), float(lon)
    if not (math.isfinite(lat) and math.isfinite(lon)
            and -90 <= lat <= 90 and -180 <= lon <= 180
            and (lat != 0 or lon != 0)):
        raise ValueError("Geçersiz koordinat")
    return lat, lon


def kaynak_hat(html):
    bulunan = {}
    for veri in json_kayitlari(html):
        for hat in hat_kayitlari(veri):
            if hat.get("departureStops") == [] and hat.get("arrivalStops") == []:
                continue
            kod = str(hat["code"]).strip()
            if not kod or not isinstance(hat.get("name"), str):
                raise ValueError("Hat kodu veya adı geçersiz")
            sonuc = {"kod": kod, "ad": hat["name"], "aktif": hat.get("isActive"), "yonler": {}}
            for yon, alan in (("gidis", "departureStops"), ("donus", "arrivalStops")):
                if not isinstance(hat.get(alan), list):
                    raise ValueError(f"{kod}: {alan} listesi okunamadı")
                duraklar = []
                for durak in hat[alan]:
                    if not isinstance(durak, dict) or durak.get("id") is None:
                        raise ValueError(f"{kod}: Durak kimliği okunamadı")
                    durak_kodu = str(durak["id"]).strip()
                    if not durak_kodu or not isinstance(durak.get("name"), str):
                        raise ValueError(f"{kod}: Durak kodu veya adı geçersiz")
                    lat, lon = koordinat(durak.get("latitude"), durak.get("longitude"))
                    duraklar.append({"kod": durak_kodu, "ad": durak["name"], "enlem": lat, "boylam": lon})
                sonuc["yonler"][yon] = duraklar
            if not any(sonuc["yonler"].values()) and sonuc["aktif"] is not False:
                raise ValueError(f"{kod}: Aktif hattın iki durak listesi de boş")
            if kod in bulunan and bulunan[kod] != sonuc:
                raise ValueError(f"{kod}: Sayfada çelişen hat kayıtları var")
            bulunan[kod] = sonuc
    if len(bulunan) != 1:
        raise ValueError(f"Sayfadan tek hat okunamadı; bulunan: {len(bulunan)}")
    return next(iter(bulunan.values()))


def db_oku():
    from db import baglanti_ac
    with baglanti_ac() as baglanti:
        try:
            with baglanti.cursor() as imlec:
                imlec.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ, READ ONLY")
                imlec.execute("SHOW transaction_read_only")
                if imlec.fetchone()[0] != "on":
                    raise RuntimeError("Salt okunur işlem açılamadı")
                imlec.execute("SET LOCAL statement_timeout = '60s'")
                sonuc = {}
                sorgular = {
                    "hatlar": "SELECT hat_kodu, hat_adi, slug, kaynak_aktif FROM public.hatlar",
                    "duraklar": "SELECT durak_kodu, durak_adi, enlem, boylam FROM public.duraklar",
                    "hat_duraklar": "SELECT hat_kodu, yon, sira, durak_kodu FROM public.hat_duraklar ORDER BY hat_kodu, yon, sira",
                }
                for tablo, sql in sorgular.items():
                    imlec.execute(sql)
                    alanlar = [d.name for d in imlec.description]
                    sonuc[tablo] = [dict(zip(alanlar, r)) for r in imlec.fetchall()]
                return sonuc
        finally:
            baglanti.rollback()


def yedek_oku(dosya):
    tablolar = {"hatlar": [], "duraklar": [], "hat_duraklar": []}
    gorulen = set()
    tablo = None
    alanlar = []
    with Path(dosya).open(encoding="utf-8-sig") as f:
        for satir in f:
            if tablo is None:
                m = re.fullmatch(r"COPY public\.(\w+) \(([^)]+)\) FROM stdin;", satir.rstrip("\r\n"))
                if m and m[1] in tablolar:
                    tablo = m[1]
                    alanlar = [a.strip() for a in m[2].split(",")]
                    gorulen.add(tablo)
                continue
            if satir.rstrip("\r\n") == r"\.":
                tablo = None
                continue
            degerler = satir.rstrip("\r\n").split("\t")
            if len(degerler) != len(alanlar):
                raise ValueError("Yedekte bozuk COPY satırı")
            kayit = dict(zip(alanlar, [None if x == r"\N" else x for x in degerler]))
            tablolar[tablo].append(kayit)
    if tablo is not None or gorulen != set(tablolar):
        raise ValueError("SQL yedeğindeki gerekli tablolar eksik veya tamamlanmamış")
    return tablolar


def metin(s):
    s = re.sub(r"^\s*\d+\s*[-–]\s*", "", str(s or ""))
    return " ".join(unicodedata.normalize("NFC", s).casefold().split())


def mesafe(a, b):
    x, y = math.radians(a[0]), math.radians(b[0])
    z = math.sin((y-x)/2)**2 + math.cos(x)*math.cos(y)*math.sin(math.radians(b[1]-a[1])/2)**2
    return 12742017.6 * math.asin(math.sqrt(min(1, max(0, z))))


def farklari_bul(hat, yerel_hat, yerel_yollar, duraklar, esik):
    farklar = []
    if metin(hat["ad"]) != metin(yerel_hat["hat_adi"]):
        farklar.append({"tur": "hat_adi", "vt": yerel_hat["hat_adi"], "motas": hat["ad"]})
    aktif = yerel_hat.get("kaynak_aktif")
    if isinstance(aktif, str):
        aktif = {"t": True, "f": False}.get(aktif)
    if isinstance(hat["aktif"], bool) and aktif != hat["aktif"]:
        farklar.append({"tur": "aktiflik", "vt": aktif, "motas": hat["aktif"]})
    for yon, kaynak in hat["yonler"].items():
        eski = yerel_yollar.get((hat["kod"], yon), [])
        yeni = [d["kod"] for d in kaynak]
        if eski != yeni:
            farklar.append({
                "tur": "durak_sirasi", "yon": yon,
                "vt_adet": len(eski), "motas_adet": len(yeni),
                "eklenen": list((Counter(yeni)-Counter(eski)).elements()),
                "kaldirilan": list((Counter(eski)-Counter(yeni)).elements()),
                "degisiklikler": [
                    {"islem": islem, "vt_sira": [a+1, b], "motas_sira": [c+1, d],
                     "vt_kodlar": eski[a:b], "motas_kodlar": yeni[c:d]}
                    for islem, a, b, c, d in SequenceMatcher(None, eski, yeni, autojunk=False).get_opcodes()
                    if islem != "equal"
                ],
            })
        for sira, d in enumerate(kaynak, 1):
            eski_d = duraklar.get(d["kod"])
            if eski_d is None:
                farklar.append({"tur": "vtde_olmayan_durak", "yon": yon, "sira": sira, "motas": d})
                continue
            if metin(eski_d["durak_adi"]) != metin(d["ad"]):
                farklar.append({"tur": "durak_adi", "yon": yon, "kod": d["kod"], "vt": eski_d["durak_adi"], "motas": d["ad"]})
            try:
                eski_k = koordinat(eski_d["enlem"], eski_d["boylam"])
                uzaklik = mesafe(eski_k, (d["enlem"], d["boylam"]))
            except (ValueError, TypeError, OverflowError):
                uzaklik = None
            if uzaklik is None or uzaklik > esik:
                farklar.append({"tur": "koordinat", "yon": yon, "kod": d["kod"],
                                "fark_metre": round(uzaklik, 2) if uzaklik is not None else None,
                                "vt": [eski_d["enlem"], eski_d["boylam"]], "motas": [d["enlem"], d["boylam"]]})
    return farklar


class Indirici:
    def __init__(self):
        self.son = 0
        self.kilit = Lock()

    def getir(self, yol):
        with self.kilit:
            time.sleep(max(0, 1.1-(time.monotonic()-self.son)))
            self.son = time.monotonic()
        url = BASE + quote(yol, safe="/-._~")
        istek = Request(url, headers={"User-Agent": "AkilliUlasim-VeriKarsilastirma/1.0", "Accept": "text/html"})
        with urlopen(istek, timeout=25) as r:
            if urlparse(r.url).hostname not in ("motas.com.tr", "www.motas.com.tr"):
                raise ValueError("Beklenmeyen yönlendirme")
            return r.read().decode("utf-8")


def rapor_yaz(rapor, dizin):
    (dizin / "rapor.json").write_text(json.dumps(rapor, ensure_ascii=False, indent=2), encoding="utf-8")
    satirlar = [
        "MOTAŞ / VERİTABANI KARŞILAŞTIRMASI",
        f"Yerel kaynak: {rapor['yerel_kaynak']}",
        f"Başlangıç (UTC): {rapor['baslangic_utc']}",
        f"Bitiş (UTC): {rapor['bitis_utc']}",
        f"Sonuç: {rapor['durum']}",
        f"Veritabanındaki hat: {rapor['vt_hat_sayisi']}",
        f"Resmî listede bağlantı: {rapor['liste_baglanti_sayisi']}",
        f"Okunabilen hat: {len(rapor['hatlar'])}",
        f"Okunamayan sayfa: {len(rapor['hatalar'])}",
        f"Fark bulunan ortak hat: {sum(bool(h['farklar']) for h in rapor['hatlar'] if h['vtde_var'])}",
        f"Kaynakta yeni hatlar: {', '.join(rapor['yeni_hatlar']) or '-'}",
        "Resmî listede görülmeyen VT hatları: " + (
            ", ".join(rapor["listede_gorulmeyen_hatlar"]) or "-"
            if rapor["durum"] in ("FARK_BULUNDU", "KONTROL_EDILEN_ALANLAR_AYNI")
            else "Tam karşılaştırma yapılamadığı için belirlenmedi"
        ),
        "",
    ]
    for h in rapor["hatlar"]:
        if h["farklar"]:
            sayac = Counter(f["tur"] for f in h["farklar"])
            satirlar.append(f"{h['kod']}: " + ", ".join(f"{k}={v}" for k, v in sorted(sayac.items())))
    for hata in rapor["hatalar"]:
        satirlar.append(f"OKUNAMADI: {hata['url']} | {hata['hata']}")
    satirlar += ["", "Veritabanına hiçbir veri yazılmadı.",
                 "Okunamayan sayfalar varsa karşılaştırma tamamlanmış sayılmaz.",
                 "Durak kodu/sırası/adı, hat adı/aktifliği ve koordinatlar karşılaştırılır.",
                 "Koordinat fark eşiği metre: " + str(rapor["koordinat_esigi_metre"]),
                 "Sefer saatleri, güzergâh çizgisi ve yürünebilirlik karşılaştırılmaz.",
                 "Tam ayrıntılar rapor.json; okunan kaynak kayıtları kaynaklar klasöründedir."]
    (dizin / "ozet.txt").write_text("\n".join(satirlar)+"\n", encoding="utf-8")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--sql-yedegi")
    p.add_argument("--limit", type=int)
    p.add_argument("--koordinat-esigi", type=float, default=1.0)
    p.add_argument("--cikti")
    args = p.parse_args()
    if args.limit is not None and args.limit < 1:
        p.error("limit pozitif olmalı")
    if not math.isfinite(args.koordinat_esigi) or args.koordinat_esigi < 0:
        p.error("koordinat eşiği sonlu ve negatif olmayan bir sayı olmalı")
    dizin = Path(args.cikti or ("rapor/motas_karsilastirma_" + datetime.now().strftime("%Y%m%d_%H%M%S_%f")))
    dizin.mkdir(parents=True, exist_ok=False)
    (dizin / "kaynaklar").mkdir()
    rapor = {"baslangic_utc": datetime.now(timezone.utc).isoformat(), "durum": "TAMAMLANAMADI",
             "yerel_kaynak": "SQL yedeği" if args.sql_yedegi else "Salt okunur veritabanı işlemi",
             "vt_hat_sayisi": 0, "liste_baglanti_sayisi": 0, "hatlar": [], "hatalar": [],
             "yeni_hatlar": [], "listede_gorulmeyen_hatlar": [], "koordinat_esigi_metre": args.koordinat_esigi}
    try:
        veri = yedek_oku(args.sql_yedegi) if args.sql_yedegi else db_oku()
        vt_hatlar = {str(h["hat_kodu"]): h for h in veri["hatlar"]}
        if not vt_hatlar:
            raise ValueError("Yerel hat tablosu boş")
        duraklar = {str(d["durak_kodu"]): d for d in veri["duraklar"]}
        yollar = defaultdict(list)
        for d in sorted(veri["hat_duraklar"], key=lambda x: (str(x["hat_kodu"]), x["yon"], int(x["sira"]))):
            yollar[(str(d["hat_kodu"]), d["yon"])].append(str(d["durak_kodu"]))
        rapor["vt_hat_sayisi"] = len(vt_hatlar)
        indir = Indirici()
        html = indir.getir("/ulasim/hatlar")
        sayfa = Sayfa(); sayfa.feed(html)
        linkler = sorted(sayfa.linkler)
        rapor["liste_baglanti_sayisi"] = len(linkler)
        rapor["liste_url"] = BASE + "/ulasim/hatlar"
        rapor["liste_yollari"] = linkler
        rapor["liste_sha256"] = hashlib.sha256(html.encode()).hexdigest()
        if not linkler:
            raise ValueError("Resmî hat listesinden bağlantı okunamadı")
        secilen = linkler[:args.limit] if args.limit else linkler
        kaynak_kodlar = set()
        def oku(link):
            html = indir.getir(link)
            hat = kaynak_hat(html)
            hat["url"] = BASE+link
            hat["okunma_utc"] = datetime.now(timezone.utc).isoformat()
            hat["sayfa_sha256"] = hashlib.sha256(html.encode()).hexdigest()
            return hat

        havuz = ThreadPoolExecutor(max_workers=4)
        bekleyen = {havuz.submit(oku, link): (i, link) for i, link in enumerate(secilen, 1)}
        try:
            for tamamlanan, gorev in enumerate(as_completed(bekleyen), 1):
                i, link = bekleyen[gorev]
                print(f"[{tamamlanan}/{len(secilen)}] {link.rsplit('/', 1)[-1]}", flush=True)
                try:
                    hat = gorev.result()
                    if hat["kod"] in kaynak_kodlar:
                        raise ValueError("Aynı hat kodu birden fazla sayfada bulundu")
                    kaynak_kodlar.add(hat["kod"])
                    (dizin / "kaynaklar" / f"{i:03d}.json").write_text(json.dumps(hat, ensure_ascii=False, indent=2), encoding="utf-8")
                    yerel = vt_hatlar.get(hat["kod"])
                    farklar = farklari_bul(hat, yerel, yollar, duraklar, args.koordinat_esigi) if yerel else []
                    rapor["hatlar"].append({"kod": hat["kod"], "url": hat["url"], "vtde_var": yerel is not None, "farklar": farklar})
                except Exception as hata:
                    rapor["hatalar"].append({"url": BASE+link, "hata": f"{type(hata).__name__}: {hata}"})
        finally:
            havuz.shutdown(wait=True, cancel_futures=True)
        rapor["hatlar"].sort(key=lambda h: h["kod"])
        rapor["yeni_hatlar"] = sorted(kaynak_kodlar-set(vt_hatlar))
        tam = len(secilen) == len(linkler) and not rapor["hatalar"]
        if tam:
            rapor["listede_gorulmeyen_hatlar"] = sorted(set(vt_hatlar)-kaynak_kodlar)
            fark_var = (rapor["yeni_hatlar"] or rapor["listede_gorulmeyen_hatlar"]
                        or any(h["farklar"] for h in rapor["hatlar"]))
            rapor["durum"] = "FARK_BULUNDU" if fark_var else "KONTROL_EDILEN_ALANLAR_AYNI"
        else:
            rapor["durum"] = "EKSIK_KARSILASTIRMA"
    except KeyboardInterrupt:
        rapor["hatalar"].append({"url": BASE, "hata": "Kullanıcı işlemi durdurdu"})
    except Exception as hata:
        rapor["hatalar"].append({"url": BASE, "hata": f"{type(hata).__name__}: {hata}"})
    rapor["bitis_utc"] = datetime.now(timezone.utc).isoformat()
    rapor_yaz(rapor, dizin)
    print(f"\nSonuç: {rapor['durum']}\nRapor: {(dizin / 'ozet.txt').resolve()}")
    return 0 if rapor["durum"] == "KONTROL_EDILEN_ALANLAR_AYNI" else (1 if rapor["durum"] == "FARK_BULUNDU" else 2)


if __name__ == "__main__":
    sys.exit(main())
