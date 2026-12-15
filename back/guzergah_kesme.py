import math
from functools import lru_cache


class BolumEslesmeHatasi(ValueError):
    pass


def _nokta(lat, lon):
    lat, lon = float(lat), float(lon)
    if not (math.isfinite(lat) and math.isfinite(lon) and
            -90 <= lat <= 90 and -180 <= lon <= 180 and (lat or lon)):
        raise ValueError('Geçersiz koordinat.')
    return lat, lon


@lru_cache(maxsize=64)
def _eslestir(noktalar, duraklar, tolerans, kesik_indeksi=None):
    r = 6371008.8
    lat0 = math.radians(sum(p[0] for p in noktalar) / len(noktalar))
    lon0 = math.radians(noktalar[0][1])
    def xy(p):
        return ((math.radians(p[1]) - lon0) * math.cos(lat0) * r,
                (math.radians(p[0]) - lat0) * r)
    duzlem = [xy(p) for p in noktalar]
    segmentler = []
    birikim = [0.0]
    for i, (a, b) in enumerate(zip(duzlem, duzlem[1:])):
        dx, dy = b[0] - a[0], b[1] - a[1]
        uzunluk = math.hypot(dx, dy)
        if uzunluk > 0.001 and i != kesik_indeksi:
            segmentler.append((i, a, dx, dy, uzunluk, birikim[-1]))
        birikim.append(birikim[-1] + uzunluk)
    if not segmentler:
        raise BolumEslesmeHatasi('Güzergâh uzunluğu yetersiz.')

    adaylar = []
    for sira, kod, lat, lon in duraklar:
        x, y = xy((lat, lon))
        bulunan = []
        for i, a, dx, dy, uzunluk, once in segmentler:
            t = max(0.0, min(1.0, ((x-a[0])*dx + (y-a[1])*dy) / uzunluk**2))
            uzaklik = math.hypot(x-a[0]-t*dx, y-a[1]-t*dy)
            if uzaklik <= tolerans:
                bulunan.append((once + t*uzunluk, uzaklik**2, i, t))
        if kesik_indeksi is not None and sira == duraklar[0][0]:
            bulunan = [a for a in bulunan if a[2] < kesik_indeksi]
        bulunan.sort()
        tekil = []
        for aday in bulunan:
            if tekil and abs(aday[0] - tekil[-1][0]) < 0.001:
                if aday[1] < tekil[-1][1]:
                    tekil[-1] = aday
            else:
                tekil.append(aday)
        if not tekil:
            raise BolumEslesmeHatasi('Durak listesiyle güzergâh geometrisi yeterince yakın değil.')
        adaylar.append(tekil)

    ileri = [[a[1] for a in adaylar[0]]]
    oncekiler = [[None] * len(adaylar[0])]
    for i in range(1, len(adaylar)):
        satir, onceki, onceki_maliyet = adaylar[i], adaylar[i-1], ileri[i-1]
        maliyet, bag = [], []
        j, en_iyi, en_iyi_j = 0, math.inf, None
        for aday in satir:
            while j < len(onceki) and onceki[j][0] < aday[0] - 0.01:
                if onceki_maliyet[j] < en_iyi:
                    en_iyi, en_iyi_j = onceki_maliyet[j], j
                j += 1
            maliyet.append(en_iyi + aday[1])
            bag.append(en_iyi_j)
        if not any(math.isfinite(v) for v in maliyet):
            raise BolumEslesmeHatasi('Durak sırası çizgi üzerinde doğrulanamadı.')
        ileri.append(maliyet)
        oncekiler.append(bag)

    son_j = min(range(len(ileri[-1])), key=lambda j: ileri[-1][j])
    en_az = ileri[-1][son_j]
    yol = [son_j]
    for i in range(len(adaylar)-1, 0, -1):
        son_j = oncekiler[i][son_j]
        yol.append(son_j)
    yol.reverse()

    geri = [None] * len(adaylar)
    geri[-1] = [a[1] for a in adaylar[-1]]
    for i in range(len(adaylar)-2, -1, -1):
        sonraki = adaylar[i+1]
        j, en_iyi = len(sonraki)-1, math.inf
        maliyet = [math.inf] * len(adaylar[i])
        for k in range(len(adaylar[i])-1, -1, -1):
            aday = adaylar[i][k]
            while j >= 0 and sonraki[j][0] > aday[0] + 0.01:
                en_iyi = min(en_iyi, geri[i+1][j])
                j -= 1
            maliyet[k] = en_iyi + aday[1]
        geri[i] = maliyet
    return adaylar, ileri, geri, yol, en_az, birikim


def yolculuk_bolumu(noktalar, duraklar, binis_sirasi, inis_sirasi, tolerans_metre=150, ring_mi=False):
    if binis_sirasi >= inis_sirasi:
        raise BolumEslesmeHatasi('Biniş sırası iniş sırasından önce olmalı.')
    try:
        hat = tuple(_nokta(p['enlem'], p['boylam']) for p in noktalar)
        tum = tuple((int(s), str(k), *_nokta(lat, lon)) for s, k, lat, lon in duraklar)
    except (ValueError, TypeError, KeyError, OverflowError) as hata:
        raise BolumEslesmeHatasi('Durak veya çizgi koordinatları geçersiz.') from hata
    siralar = [d[0] for d in tum]
    if len(hat) < 2 or len(tum) < 2 or siralar != sorted(set(siralar)):
        raise BolumEslesmeHatasi('Durak sıraları veya çizgi eksik.')
    if binis_sirasi not in siralar or inis_sirasi not in siralar:
        raise BolumEslesmeHatasi('Seçilen durak sırası hat yönünde bulunamadı.')
    bas_i, son_i = siralar.index(binis_sirasi), siralar.index(inis_sirasi)
    kesik = None
    birlesim_mesafesi = 0.0
    try:
        eslesme = _eslestir(hat, tum, tolerans_metre)
    except BolumEslesmeHatasi as ilk_hata:
        eslesme = None
        if ring_mi:
            lat1, lon1 = map(math.radians, hat[-1])
            lat2, lon2 = map(math.radians, hat[0])
            a = math.sin((lat2-lat1)/2)**2 + math.cos(lat1)*math.cos(lat2)*math.sin((lon2-lon1)/2)**2
            birlesim_mesafesi = 6371008.8 * 2 * math.asin(math.sqrt(min(1.0, a)))
            if birlesim_mesafesi > 500:
                raise BolumEslesmeHatasi('Ring çizgisinin başlangıç ve bitişi birbirinden çok uzak.')
            kesik = len(hat)-1
            hat = hat + hat
            eslesme = _eslestir(hat, tum, tolerans_metre, kesik)
        else:
            ters_hat = hat[::-1]
            try:
                eslesme = _eslestir(ters_hat, tum, tolerans_metre)
                hat = ters_hat
            except BolumEslesmeHatasi:
                bolum_duraklar = tum[bas_i:son_i + 1]
                for aday_hat in (hat, ters_hat):
                    try:
                        eslesme = _eslestir(aday_hat, bolum_duraklar, tolerans_metre)
                        hat = aday_hat
                        tum = bolum_duraklar
                        bas_i, son_i = 0, len(bolum_duraklar) - 1
                        break
                    except BolumEslesmeHatasi:
                        continue
            if eslesme is None:
                raise ilk_hata
    adaylar, ileri, geri, yol, en_az, birikim = eslesme
    if kesik is not None:
        ilk = adaylar[0][yol[0]][0]
        son = adaylar[-1][yol[-1]][0]
        if son - ilk > birikim[kesik+1] + 2*tolerans_metre:
            raise BolumEslesmeHatasi('Durak listesi tek ring turuyla eşleştirilemedi.')
    for i in (bas_i, son_i):
        secilen = adaylar[i][yol[i]]
        for j, aday in enumerate(adaylar[i]):
            maliyet = ileri[i][j] + geri[i][j] - aday[1]
            if abs(aday[0] - secilen[0]) > 100 and maliyet <= en_az + 25*len(tum):
                raise BolumEslesmeHatasi('Tekrarlanan güzergâh bölümü güvenle ayırt edilemedi.')
    bas, son = adaylar[bas_i][yol[bas_i]], adaylar[son_i][yol[son_i]]
    def konum(aday):
        i, t = aday[2], aday[3]
        return {'enlem': hat[i][0]+t*(hat[i+1][0]-hat[i][0]),
                'boylam': hat[i][1]+t*(hat[i+1][1]-hat[i][1])}
    parcalar = []
    if kesik is not None and bas[2] <= kesik < son[2]:
        ilk = [konum(bas)]
        for i in range(bas[2]+1, kesik+1):
            ilk.append({'enlem': hat[i][0], 'boylam': hat[i][1]})
        ikinci = []
        for i in range(kesik+1, son[2]+1):
            ikinci.append({'enlem': hat[i][0], 'boylam': hat[i][1]})
        ikinci.append(konum(son))
        parcalar = [ilk, ikinci]
    else:
        parca = [konum(bas)]
        for i, mesafe in enumerate(birikim):
            if bas[0] + 0.001 < mesafe < son[0] - 0.001:
                parca.append({'enlem': hat[i][0], 'boylam': hat[i][1]})
        parca.append(konum(son))
        parcalar = [parca]
    temiz_parcalar = []
    for parca in parcalar:
        tekil = []
        for nokta in parca:
            if not tekil or nokta != tekil[-1]:
                tekil.append(nokta)
        if len(tekil) >= 2:
            temiz_parcalar.append(tekil)
    if not temiz_parcalar:
        raise BolumEslesmeHatasi('Gösterilebilir yolculuk çizgisi bulunamadı.')
    if son[0] - bas[0] < 0.01:
        raise BolumEslesmeHatasi('Yolculuk bölümü uzunluğu yetersiz.')
    return {'noktalar': temiz_parcalar[0] if len(temiz_parcalar) == 1 else [],
            'parcalar': temiz_parcalar,
            'ring_baslangici_kaydirildi': kesik is not None,
            'cizilmeyen_birlesim_mesafesi_metre': round(birlesim_mesafesi, 2) if len(temiz_parcalar) > 1 else 0.0,
            'kapsam': 'binis_inis_araligi',
            'binis_sirasi': binis_sirasi, 'inis_sirasi': inis_sirasi,
            'eslestirme': 'tum_duraklarin_sirasiyla_geometriye_yaklastirilmasi',
            'eslestirme_toleransi_metre': tolerans_metre,
            'en_buyuk_durak_cizgi_uzakligi_metre': round(max(
                math.sqrt(adaylar[i][j][1]) for i, j in enumerate(yol)), 2)}
