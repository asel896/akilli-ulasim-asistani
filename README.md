# Akıllı Ulaşım Asistanı

Malatya için LLM destekli adres çözümleme ve mobil toplu taşıma yönlendirme asistanı bitirme projesidir.

Projenin amacı, kullanıcının doğal dille yazdığı yolculuk isteğinden başlangıç ve hedef bilgilerini çıkararak uygun durak ve toplu taşıma hattını bulmasına yardımcı olmaktır.

FastAPI backend'i ile Flutter arayüzü entegre edilmiştir. Doğrudan ve tek aktarmalı rota araması, aday yer/durak seçimi, harita üzerinde yolculuk bölümü gösterimi ve kullanıcı tarafından başlatılan ön plan konum takibi geliştirilmiştir.

Android telefonda konum alma, mesafe gösterimi, deneme ekran uyarısı ve titreşim doğrulanmıştır. Otomatik yaklaşma uyarısı kontrollü konum akışıyla test edilmiştir; gerçek yolculukta otomatik yaklaşma uyarısının saha testi henüz yapılmamıştır. Proje geliştirme ve doğrulama aşamasındadır.

Bu belgedeki son durum: **3 Aralık 2026**. Önceki değerlendirmeler aşağıda tarihsel sonuçlar olarak korunmuştur.

## Tamamlanan Çalışmalar

### Veri toplama ve veritabanı

- MOTAŞ hat listesinden 124 farklı hat bağlantısı toplandı.
- Hatların kaynakta mevcut gidiş ve dönüş durak listeleri indirildi.
- Durak kodları, adları, sıraları ve koordinatları okundu.
- Veriler JSON dosyalarına kaydedildi ve PostgreSQL'e aktarıldı.
- Güzergâh varyantları ve sıralı koordinat noktaları aktarıldı.
- Veri yapısı, koordinat aralıkları ve kaynakla tutarlılık kontrol edildi.
- Gün ve yön bazındaki sefer saatleri veritabanına aktarıldı.

### Adres çözümleme ve koordinat arama

- Gemini ile doğal dildeki yolculuk isteklerinden başlangıç ve hedef bilgileri çıkarıldı.
- Sonuçlar yapılandırılmış JSON olarak sunuldu.
- Türkçe karakter, yazım hatası, kısaltma ve birleşik–ayrı yazım farklılıkları için durak eşleştirmesi geliştirildi.
- Birden fazla eşleşmede aday duraklar ve eşleşme türleri gösterildi.
- Eksik veya fazla genel konum bilgilerinde açıklayıcı yanıtlar hazırlandı.
- Durak eşleşmelerinde veritabanındaki koordinatlar kullanıldı.
- Açık adresler için OpenStreetMap Nominatim ile koordinat araması eklendi.
- Yapı ve işletme adresleriyle aynı adlı otobüs durakları ayrı alanlarda gösterildi.
- Açıkça durak istendiğinde, bulunamayan durağın yerine adres koordinatı kullanılmaması sağlandı.
- API kota hataları ele alındı ve test sonuçlarının korunarak devam ettirilmesi sağlandı.

### Backend ve rota algoritması

- Haversine formülüyle koordinata yakın duraklar bulundu.
- Duraklar kuş uçuşu mesafelerine göre sıralandı.
- Duraktan geçen hatlar, yön ve durak sırasıyla sorgulanabilir hâle getirildi.
- Hatların gidiş ve dönüş durakları ayrı listelerle sunuldu.
- Başlangıç ve hedef koordinatlarının çevresindeki aday duraklar arasında doğrudan hat araması eklendi.
- Rota eşleştirmesinde aynı hat, aynı yön ve biniş sırasının inişten önce olması koşulları kullanıldı.
- Doğal dilde adres çözümleme ile yakın durak ve doğrudan rota araması birleştirildi.
- Mevcut `/yol-tarifi` ucunda doğrudan ve tek aktarmalı seçenekler sunuldu.
- Yakın aktarma durakları arasındaki yaklaşık mesafeler ve seçilen güne ait hat kalkış saatleri gösterildi.

### Yer kataloğu, mobil arayüz ve harita

- `yerler` ve `yer_adlari` tablolarıyla yerel yer adı ve alternatif ad kataloğu eklendi.
- Belirsiz yer ve durak eşleşmeleri kullanıcıya seçim penceresinde sunuldu.
- Elle girilen katalog koordinatları doğrulanmış konum kabul edilmedi; gerektiğinde Nominatim veya kullanıcı tarafından seçilen durak kullanıldı.
- Geniş yerlerin harita alan sınırları mevcutsa alan içindeki duraklar değerlendirildi.
- Flutter arayüzünde doğrudan/tek aktarmalı rota kartları, alternatif biniş ve iniş durakları gösterildi.
- OpenStreetMap üzerinde başlangıç, biniş, aktarma, iniş ve hedef işaretleri gösterildi.
- Durak sıraları ve güzergâh geometrisiyle yaklaşık eşleştirilebilen biniş–iniş bölümleri renkli çizildi. Bölüm doğrulanamadığında tam hat yönü gri gösterildi.
- Ring hatlarda kaynak çizgisinin farklı başlangıç noktaları ele alındı; birleştirme boşlukları yapay çizgiyle kapatılmadı ve kullanıcıya açıklandı.

### Konum ve yolculuk takibi

- Kullanıcı izniyle cihazdan başlangıç konumu alındı; ölçüm zamanı ve bildirilen doğruluk gösterildi.
- Başlangıç konumu 60 saniyeden eskiyse yeniden ölçüm istendi.
- Harita ekranında kullanıcı başlatınca konum akışı dinlendi; izlenen durağa kuş uçuşu mesafe gösterildi.
- Yaklaşma için en fazla 15 saniyelik, bildirilen doğruluğu en fazla 150 m olan ölçümler değerlendirildi. Mesafe ile doğruluk değerinin toplamı 250 m içinde olmalı; en az 3 saniye arayla iki farklı güncel ölçümle doğrulanmalıdır.
- Bir etap için yaklaşma uyarısı bir kez üretilir. Aktarmada önce aktarma için iniş, kullanıcı ikinci etabı başlatınca son iniş durağı izlenir.
- Desteklenen Android cihazda süreli titreşim kullanıldı; Samsung SM A556E üzerinde deneme uyarısında titreşim doğrulandı.
- Ekrandan çıkınca, uygulama arka plana geçince veya güvenilir ölçüm 30 saniye boyunca gelmezse takip durdurulur. Arka plan/ekran kilitli takip servisi yoktur.
- Mavi 400 m çember ilk rota aramasının durak arama çevresidir; konum doğruluğu veya canlı takip alanı değildir.

## Veri Kontrol Sonuçları

İlk veri toplama ve aktarım çalışmasında elde edilen sonuçlar:

| Kontrol | Sonuç |
|---|---:|
| Okunan hat dosyası | 124 |
| Benzersiz durak kodu | 3.820 |
| Hat, yön ve sıra bazında durak kaydı | 10.323 |
| Aynı kodda farklı ad veya koordinat bulunan durak | 0 |
| Güzergâh varyantı | 211 |
| Güzergâh koordinat noktası | 110.069 |
| Kaynakla karşılaştırmada eksik veya fazla nokta | 0 |
| Kaynakla koordinatı farklı nokta | 0 |
| Aktarılan sefer kaydı | 23.517 |
| Sefer saati bulunan hat sayısı | 122 |

37 hattın dönüş durak listesi boştur. Bunların 36'sında kaynak güzergâh başlığı RİNG, 100 kodlu hatta ise GÖREVLİ olarak tanımlanmıştır. Boş dönüş listelerinden yapay dönüş güzergâhı üretilmemiştir.

100 ve 253 kodlu hatların incelenen kaynak çizelgelerinde sefer saati bulunmamıştır.

Bu kontroller verilerin güncelliğini veya sahadaki doğruluğunu garanti etmez. Koordinatlar için yapılan ilk kontrol sayısal geçerlilik ve aralık kontrolüdür.

### 27 Kasım 2026 MOTAŞ karşılaştırması ve güncellemesi

124 hattın tamamı karşılaştırıldı; ilk karşılaştırmada 19 ortak hattı etkileyen farklar bulundu. Etkilenen kayıtlar yedeklenerek 3 durak adı, 1 durak koordinatı ve 7 hat/yön listesi güncellendi. Hat–durak bağlantısı **10.320** oldu; benzersiz durak sayısı **3.820** olarak kaldı.

Güncelleme sonrası gerçek durak sıralarıyla 10.530 rota motoru denemesinde hata bulunmadı. Hiçbir hatta bağlı olmayan `10362` ve `11726` kodlu iki durak uyarı olarak korundu; silinmedi.

Son karşılaştırma `KONTROL_EDILEN_ALANLAR_AYNI` sonucunu verdi. Bu sonuç, **o çalıştırmada** karşılaştırılan hat bilgileri, durak kodları/sıraları/adları ve 1 m eşikle koordinatlar içindir. Sefer saatleri, güzergâh çizgileri, yürünebilirlik ve canlı hizmet karşılaştırılmadı. İlk aktarımın 211 güzergâh/110.069 nokta sayısı, bu çizgilerin daha sonra güncel kaynakla yeniden eşleştiğini kanıtlamaz.

## Kullanılan Teknolojiler

- Python
- FastAPI
- Pydantic
- Google Gemini API
- Requests
- BeautifulSoup
- PostgreSQL
- Psycopg
- python-dotenv
- OpenStreetMap Nominatim
- Flutter / Dart ve `material_ui`
- `flutter_map`, `latlong2`, `geolocator`, `vibration`, `http`, `url_launcher`

## Kurulum

Aşağıdaki komutlar Windows PowerShell içindir. Komutları proje klasöründe çalıştırın.

### 1. Sanal ortam oluşturma

```powershell
python -m venv .venv
```

### 2. Kütüphaneleri kurma

```powershell
.\.venv\Scripts\python.exe -m pip install -r back/requirements.txt
```

### 3. Veritabanını hazırlama

PostgreSQL'de UTF-8 kodlamasına sahip `akilli_ulasim` adlı boş bir veritabanı oluşturun.

Bu veritabanında `back/schema.sql` ve ardından `back/yer_katalogu.sql` dosyalarını çalıştırın. `back/schema.sql` sefer saatleri tablosunu da içerir; `back/sefer_saatleri.sql` aynı tabloyu ayrı kurmak için korunmuştur ve `IF NOT EXISTS` kullanır. SQL dosyaları tablo yapısını oluşturur; hat/durak verilerinin aktarılması ayrıca gerekir.

### 4. Bağlantı ayarları

Proje klasöründe `.env` dosyası oluşturup kendi bilgilerinizi girin:

```dotenv
DB_HOST=localhost
DB_PORT=5432
DB_NAME=akilli_ulasim
DB_USER=postgres
DB_PASSWORD="kendi_sifreniz"
GEMINI_API_KEY=kendi_gemini_api_anahtariniz
```

`.env` dosyası Git tarafından takip edilmez. Gerçek API anahtarlarını ve veritabanı parolalarını GitHub'a yüklemeyin.

### 5. Bağlantıyı test etme

```powershell
Push-Location back
..\.venv\Scripts\python.exe -X utf8 db_baglanti.py
Pop-Location
```

### 6. API'yi çalıştırma

Veri aktarımını tamamladıktan sonra:

```powershell
Push-Location back
..\.venv\Scripts\python.exe -m fastapi dev main.py
Pop-Location
```

- API: http://127.0.0.1:8000
- Swagger: http://127.0.0.1:8000/docs
- OpenAPI: http://127.0.0.1:8000/openapi.json

Bu komut geliştirme sunucusunu başlatır.

## Veri Toplama ve Aktarma

Komutları aşağıdaki sırayla çalıştırın:

```powershell
Push-Location back
..\.venv\Scripts\python.exe -X utf8 hat_listesi.py
..\.venv\Scripts\python.exe -X utf8 hatlari_indir.py
..\.venv\Scripts\python.exe -X utf8 veri_dogrulama.py
..\.venv\Scripts\python.exe -X utf8 yon_kontrol.py
..\.venv\Scripts\python.exe -X utf8 durak_tutarlilik.py
..\.venv\Scripts\python.exe -X utf8 veri_aktar.py
..\.venv\Scripts\python.exe -X utf8 hat_bilgileri_guncelle.py
..\.venv\Scripts\python.exe -X utf8 guzergah_aktar.py
..\.venv\Scripts\python.exe -X utf8 guzergah_kontrol.py
..\.venv\Scripts\python.exe -X utf8 seferleri_aktar.py
Pop-Location
```

İndirilen dosyalar `back/veriler/` klasöründe tutulur ve GitHub'a yüklenmez. Veri toplama kodları kaynak sitenin mevcut yapısına bağlıdır.

`veri_aktar.py` ilk aktarım için hazırlanmıştır. Mevcut kayıtlarla çakışan kayıtları atlar; veri güncelleme veya eski kayıtları silme yapmaz.

### Yer adlarını yükleme

Tablolar oluşturulduktan ve `.env` bağlantısı hazırlandıktan sonra isteğe bağlı yer kataloğu yükleyicisi:

```powershell
Push-Location back
..\.venv\Scripts\python.exe -X utf8 yerleri_ekle.py
Pop-Location
```

**Bu komut veritabanına yazar.** `manuel` kaynaklı kayıtları ekler; aynı kaynak/kimlikteki kayıtların adını, türünü ve koordinatını günceller, alternatif adlarını yeniden yükler. Mevcut kayıtlar elle düzenlendiyse önce yedekleyin ve betiği inceleyin. İçindeki koordinatlar bağımsız doğruluk kanıtı değildir.

## Veritabanı Yapısı

- `hatlar`: Hat kodu, adı, sayfa kimliği ve diğer hat bilgileri.
- `duraklar`: Durak kodu, adı ve koordinatları.
- `hat_duraklar`: Hatların yönlere göre sıralı durak ilişkileri.
- `guzergahlar`: Hatların güzergâh varyantları, kaynak yönleri ve diğer güzergâh bilgileri.
- `guzergah_noktalari`: Her güzergâhın sıralı koordinat noktaları.
- `sefer_saatleri`: Hat, gün ve yön bazında kalkış saatleri ve açıklamalar.
- `yerler`: Yer adı, türü, koordinatı, varsa alanı ve kaynak kimliği.
- `yer_adlari`: Yer kayıtlarının alternatif adları ve kısaltmaları.

Hatların kaynak aktiflik ve kategori bilgileri de saklanmaktadır.

Güzergâh başlıklarına göre 36 hat ring, 1 hat görevli olarak sınıflandırılmış; diğer 87 hat belirsiz bırakılmıştır. Bu sınıflandırma, yolcu kullanımına uygunluk doğrulaması değildir.

Aynı durak, bir güzergâhta farklı sıralarda tekrar bulunabilir.

## API Uçları

| Yöntem | Uç | İşlev |
|---|---|---|
| GET | `/` | API ana sayfası |
| GET | `/saglik` | Uygulamanın yanıt verdiğini kontrol eder |
| POST | `/adres-coz` | Başlangıç ve hedefi çözümler; durak veya adres koordinatı döndürür |
| POST | `/geocode` | Verilen adresi Nominatim ile koordinata dönüştürür |
| POST | `/yol-tarifi` | Durak eşleşmelerinden doğrudan veya tek aktarmalı seçenekler arar |
| GET | `/duraklar/yakin` | Koordinat çevresindeki durakları mesafeye göre sıralar |
| GET | `/duraklar/{durak_kodu}/hatlar` | Duraktan geçen hatları yön ve sıra bilgisiyle getirir |
| GET | `/hatlar/{hat_kodu}/duraklar` | Hattın gidiş ve dönüş duraklarını sıralı getirir |
| POST | `/rota/koordinat` | İki koordinatın aday durakları arasında doğrudan, yoksa tek aktarmalı seçenek arar |
| POST | `/rota/dogal-dil` | Doğal dil veya cihaz başlangıç koordinatından doğrudan/tek aktarmalı rota arar |
| GET | `/hatlar/{hat_kodu}/harita-guzergahi` | Seçilen hat/yön geometrisini veya doğrulanabilen yolculuk bölümünü getirir |

`/saglik` ucu Gemini, Nominatim ve veritabanının tamamının erişilebilir olduğunu doğrulamaz.

### Adres çözümleme örneği

`POST /adres-coz`

```json
{
  "metin": "Maliye durağından MAŞTİ Otogar durağına nasıl giderim?",
  "baslangic_turu": "durak",
  "hedef_turu": "durak"
}
```

Konum türleri `otomatik`, `durak` veya `adres` olabilir.

Adres isteklerinde aynı adlı duraklar `ayni_adli_duraklar` alanında ayrıca gösterilebilir. Bu adaylar yapının gerçek koordinatı veya coğrafi olarak en yakın durakları olarak kabul edilmez.

### Yakın durak örneği

`GET /duraklar/yakin`

```text
enlem=38.3523009
boylam=38.315757
yaricap_metre=1000
limit=5
```

Duraklar Haversine mesafesine göre yakından uzağa sıralanır. Mevcut uygulamada yakın durak verileri 60 saniye süreyle bellekte önbelleğe alınır.

### Koordinattan rota örneği

`POST /rota/koordinat`

```json
{
  "baslangic": {
    "enlem": 38.3523009,
    "boylam": 38.315757
  },
  "hedef": {
    "enlem": 38.3407705,
    "boylam": 38.256446
  },
  "yaricap_metre": 1000,
  "aday_limiti": 10,
  "sonuc_limiti": 5
}
```

Başlangıç ve hedef çevresindeki adaylar için önce doğrudan hat aranır. Doğrudan seçenek yoksa tek aktarmalı seçenekler değerlendirilir. Her etapta aynı hat/yön ve binişin inişten önce olması koşulları korunur.

Doğrudan seçenekler aktarmaya önceliklidir. Erişim ve aktarma mesafeleri kuş uçuşudur; sıralama en kısa yolculuk süresini garanti etmez.

`adaylar_kisitlandi: true`, yarıçap içindeki tüm durakların aday sınırı nedeniyle değerlendirilmediğini gösterir. Sonuç bulunmaması bütün ulaşım ağında rota olmadığı anlamına gelmez.

### Doğal dilden rota örneği

`POST /rota/dogal-dil`

```json
{
  "soru": "Taşhoron Kilisesi, Malatya konumundan MAŞTİ Otogar durağına nasıl giderim?",
  "baslangic_turu": "adres",
  "hedef_turu": "durak",
  "yaricap_metre": 1000,
  "aday_limiti": 10,
  "sonuc_limiti": 5
}
```

Adres çözümlendiğinde koordinat çevresindeki durak adayları değerlendirilir. Açıkça durak belirtildiğinde eşleşen durak adayları korunur.

Kullanıcının gerçek koordinatı verilmediğinde, belirtilen durağa erişim mesafesi bilinmediği için ilgili mesafe alanı `null` döner.

### Harita geometrisi

Örnek istek:

```text
GET /hatlar/17A/harita-guzergahi?yon=gidis&binis_sirasi=3&inis_sirasi=34
```

`yon`, `gidis` veya `donus` olmalıdır. Biniş ve iniş sıraları birlikte verilir; biniş sırası inişten küçük olmalıdır. Sıralar verilmezse seçilen yönün tam çizgisi istenir. Bölüm doğrulanamadığında API tam yön geometrisini açıklamayla döndürebilir; bu, doğrulanmış yolculuk bölümü değildir. `parcalar` ayrı çizilmeli, aradaki kaynak boşluğu düz çizgiyle birleştirilmemelidir.

## Flutter Uygulamasını Çalıştırma

Flutter SDK, Android geliştirme araçları ve bağımlılıklarla uyumlu bir Dart sürümü gerekir. Sürüm koşulu için `mobil/pubspec.yaml` dosyasını esas alın. Proje `material_ui` kullanır; importları otomatik olarak `flutter/material.dart` ile değiştirmeyin.

API'yi proje kökünde ayrı terminalde açık tutun. Başka terminalde:

```powershell
cd mobil
flutter pub get
flutter analyze
flutter test
flutter run -d chrome --release --web-port 5173
```

Arayüz: [http://localhost:5173](http://localhost:5173). Komutlar `pubspec.yaml` bulunan `mobil` klasöründe çalıştırılmalıdır. Geliştirme sırasında görülen harita debug assertion sorununa karşı doğrulanan çalıştırma biçimi `--release` olmuştur; debug sorununun kalıcı olarak çözüldüğü iddia edilmez.

### Android telefonda USB ile deneme

1. Telefonun geliştirici seçeneklerini ve USB hata ayıklamasını açın.
2. USB ile bağlayıp bilgisayarın hata ayıklama iznini telefonda onaylayın.
3. `flutter devices` ile cihaz kimliğini bulun.
4. FastAPI bilgisayarda çalışırken telefonun 8000 portunu bilgisayara yönlendirin.

Windows'ta varsayılan Android SDK konumu için, `mobil` klasöründe (yer tutucuyu kendi cihaz kimliğinizle değiştirin):

```powershell
$cihaz = 'CIHAZ_KIMLIGI'
& "$env:LOCALAPPDATA\Android\sdk\platform-tools\adb.exe" -s $cihaz reverse tcp:8000 tcp:8000
flutter run -d $cihaz --release
```

SDK farklı konumdaysa `mobil/android/local.properties` içindeki `sdk.dir` yolunu kullanın. Bu dosya kişisel ayardır, Git'e eklenmez.

- Uygulamadaki `127.0.0.1:8000` adresi gerçek telefonda ancak USB port yönlendirmesiyle bilgisayardaki API'ye ulaşır. USB yeniden bağlandıktan sonra yönlendirme komutunu tekrarlamak gerekebilir.
- Konum izninde “Uygulamayı kullanırken” ve mümkünse “Kesin konum” seçilir; izin verilmesi konum doğruluğu garantisi değildir.
- Android manifestinde internet, yaklaşık/kesin konum ve titreşim izinleri tanımlıdır. Yerel HTTP denemesi için açık olan `usesCleartextTraffic` ayarı üretim dağıtımı için HTTPS ve uygun ağ güvenliği yapılandırmasıyla yeniden ele alınmalıdır.
- Bu kurulum bilgisayarda çalışan API'ye bağlı bir geliştirme denemesidir; bağımsız dağıtılmış mobil hizmet değildir.

### Kullanım

Başlangıç ve hedef girilir veya “Konumumu kullan” seçilir; “Rota bul” ile seçenekler listelenir. Belirsizlik varsa aday seçilir. “Haritada göster” ekranında “Araca bindim, takibi başlat” ile ilgili iniş durağı izlenir. “Uyarıyı dene” yalnızca deneme uyarısıdır; otomatik yaklaşmanın çalıştığını kanıtlamaz. “Takibi bitir” ölçümleri durdurur.

Chrome Sensors denemesinde eski zaman damgalı konumlar gözlenmiştir; uygulama bu ölçümleri reddeder. Normal kullanıma dönerken Sensors konumunu “No override” yapın. Simülasyonu çalıştırmak için gerçek ölçümlerin güncellik kontrolü kaldırılmamalıdır.

## Test Sonuçları

### Güncel yazılım ve cihaz kontrolleri

3 Aralık 2026 itibarıyla kaydedilen kontroller:

| Kontrol | Sonuç / kapsam |
|---|---|
| Flutter statik analiz | `No issues found` |
| Flutter test paketi | 34 test geçti |
| Yolculuk takibi alt kümesi | 6 test geçti; 34 testin içinde yer alır |
| Temel rota/yer testleri | Önceki çalıştırmada 16 test geçti |
| Güzergâh bölümü/ring kontrolleri | Geliştirme sırasında 26 Python testi geçti |
| Gerçek Android cihaz | Konum alma, mesafe, başlat/durdur, ekran deneme uyarısı ve titreşim doğrulandı |
| Otomatik yaklaşma | Kontrollü konum akışında tek uyarı ve dinlemenin kapanması doğrulandı |
| Gerçek yolculukta otomatik yaklaşma | Henüz doğrulanmadı |

Yolculuk takibi testleri; kullanıcı başlatmadan ölçüm dinlenmemesini, yaklaşma uyarısının bir kez üretilmesini, ekran kapanınca/arka plana geçince iptali, ikinci aktarma etabının kendiliğinden başlamamasını ve 30 saniyelik güvenilir ölçüm kesintisini kapsar. Testte titreşim çağrısı taklit edilir; fiziksel titreşim ayrıca Android cihazda denendi.

Aşağıdaki adres ve performans sonuçları daha önceki sürümlerde raporlanan ölçümlerdir; son kodun yeniden ölçümü veya 34 Flutter testinin sonucu olarak yorumlanmamalıdır.

### Adres çözümleme ve durak eşleştirme

İlk değerlendirmede 10 yolculuk sorgusunun başlangıç ve hedef bilgileri ayrı ayrı kontrol edilmiş, toplam 20 kontrolün tamamı doğru bulunmuştur.

Daha sonra test seti 100 sorguya genişletilmiştir. Set; normal ifadeler, kısaltmalar, Türkçe karaktersiz yazımlar, yazım hataları, benzer adlar, eksik bilgiler, bulunamayan yerler ve fazla genel konumlar içerir.

Kota hatalarından devam edilerek tamamlanan bir çalıştırmada:

| Ölçüm | Sonuç |
|---|---:|
| Toplam sorgu | 100 |
| Değerlendirilen sorgu | 98 |
| HTTP 503 ile sonuçlanan sorgu | 2 |
| Tüm ölçütleri karşılayan sorgu | 89 |
| Teknik hatalar dahil tam doğruluk | %89 |
| Değerlendirilen sorgularda iki ucun durak eşleştirmesi | 98/98 |
| Yeniden denenen HTTP 429 yanıtı | 7 |

Tam doğruluk; başlangıç ve hedef adlarının, durak eşleştirmelerinin ve başarı alanının test beklentilerine uygunluğunu birlikte değerlendirir.

Bu set geliştirme sırasında tekrar kullanılmıştır. Sonuçlar bağımsız ve daha önce görülmemiş sorgulardaki başarıyı göstermez.

### Koordinat doğruluğu

Yazım hatası içeren 20 adreslik bir başlangıç seti hazırlanmıştır. Dönen koordinatın referansa en fazla 50 metre uzaklıkta olması başarı koşulu olarak belirlenmiştir.

Referans incelemesinde Taşhoron Kilisesi ve Somuncu Baba koordinatları bağımsız kaynaklarla düzeltilmiş, önceki sonuçlar korunmuştur.

Arslantepe Höyüğü için karşılaştırılacak kesin noktanın belirsizliği, Tevfik Temelli Caddesi 21. Sokak için ise konumun doğrulanamaması nedeniyle iki örnek değerlendirme dışında raporlanmıştır.

Son düzeltme ölçümünde:

| Grup | Sonuç |
|---|---:|
| Durak örnekleri | 16/16 doğru |
| Referansı geçerli durak dışı adresler | 2/2 doğru |
| Değerlendirilen toplam | 18/18 doğru |
| Referansı belirsiz örnek | 2 |

Bu sonuç, referansı geçerli 18 örnekte %100 başarıdır. İki örneğin değerlendirme dışında olması ve setin geliştirme sırasında kullanılması nedeniyle bütün adresler için %100 doğruluk veya bağımsız bir genel başarı garantisi olarak yorumlanamaz.

### Backend performansı

Üç sorgulama ucunda 20'şer, koordinattan rota ucunda iki yönde 20'şer olmak üzere toplam 100 ardışık yerel HTTP isteği ölçülmüştür.

| Uç / Senaryo | İstek | Ortalama | P95 | En yüksek |
|---|---:|---:|---:|---:|
| Yakın duraklar | 20 | 24,49 ms | 26,64 ms | 193,74 ms |
| Duraktan geçen hatlar | 20 | 89,54 ms | 107,80 ms | 204,53 ms |
| 2A hattının durakları | 20 | 82,98 ms | 104,90 ms | 129,84 ms |
| Koordinattan Maliye → MAŞTİ | 20 | 60,35 ms | 63,32 ms | 218,15 ms |
| Koordinattan MAŞTİ → Maliye | 20 | 50,23 ms | 53,65 ms | 57,83 ms |

Ölçülen 100 isteğin tamamı başarılı ve 500 ms altında sonuçlanmıştır. Koordinattan rota ölçümündeki 40 istekte rota bulunamaması veya hatalı biniş–iniş sırası görülmemiştir.

Bu ölçümler seçilen sorgulara, yerel ortama ve ardışık isteklere aittir. Yakın durak sorgularında önbellek etkisi vardır. Sonuçlar eşzamanlı yükü veya tüm konumları kapsamaz.

Doğal dil rota ucunda iki örneğin toplam süresi yaklaşık 4,18 ve 4,81 saniyedir. Bu süreler Gemini ve gerektiğinde geocoding çağrılarını içerir. Bu uç için 500 ms hedefi karşılanmamıştır.

Yanıtlardaki `islem_suresi_ms` alanı endpoint içindeki işlem süresidir. PowerShell ölçümleri ise yerel HTTP isteğinin tamamını kapsar.

## Testleri Çalıştırma

Aşağıdaki birim/widget testleri için çalışan FastAPI veya canlı Gemini gerekmez.

Proje kökünde Python testleri:

```powershell
Push-Location back
..\.venv\Scripts\python.exe -m unittest test_rota_guvenilirligi test_guzergah_kesme test_harita_guzergahi test_konum_onerileri test_secili_konum_rotasi -v
Pop-Location
```

Flutter testleri `mobil` klasöründe:

```powershell
flutter analyze
flutter test
flutter test test/yolculuk_takibi_test.dart --reporter expanded
```

Aşağıdaki HTTP adres değerlendirmeleri ise FastAPI açıkken başka terminalde çalıştırılır. `adres_testi_beklentiler.json` şu an yerel değerlendirme dosyasıdır; önceki 100 sorguluk sonucu yeniden üretmek için aynı beklenti dosyası ve referanslar gerekir. Bu dosyanın depoda bulunduğu varsayılmamalıdır.

### Durak eşleştirme testi

Mevcut sabitlenmiş `adres_testi_beklentiler.json` dosyasıyla:

```powershell
Push-Location back
..\.venv\Scripts\python.exe .\adres_testi.py --aralik 15
Pop-Location
```

Tamamlanan sorgular korunur. Gemini 429 yanıtlarında betik bekleyip yeniden deneyebilir. Süre sınırları günlük kotayı artırmaz.

Beklenti dosyası testten önce hazırlanmış ve kontrol edilmiş olmalıdır. Referansları gerçek API sonuçlarına bakarak başarıyı yükseltmek amacıyla değiştirmeyin.

### Koordinat referanslarını ilk kez hazırlama

Ham MOTAŞ JSON dosyaları `back/veriler/` klasöründeyken:

```powershell
Push-Location back
..\.venv\Scripts\python.exe .\adres_testi.py --koordinat-hazirla
Pop-Location
```

Bu adım API'ye istek göndermez.

### Koordinat testi

```powershell
Push-Location back
..\.venv\Scripts\python.exe .\adres_testi.py --koordinat --aralik 15
Pop-Location
```

### Düzeltilmiş referanslarla ayrı ölçüm

Önceki referans dosyası mevcutken:

```powershell
Push-Location back
..\.venv\Scripts\python.exe .\adres_testi.py --koordinat --koordinat-v2 --deney duzeltme-1 --aralik 15
Pop-Location
```

Aynı deney adıyla yeniden çalıştırma, kaydedilmiş sonuçlardan devam eder. Kod değişikliğinden sonra yeni bir ölçüm yapmak için farklı bir deney adı kullanın.

Test kayıtları Windows'ta `%LOCALAPPDATA%` altında ilgili `akilli-ulasim-*` klasörlerine yazılır. Bu klasörler otomatik olarak GitHub'a gönderilmez.

## MOTAŞ Karşılaştırma ve Bakım Araçları

Proje kökünde salt okunur veritabanı/rota kontrolü:

```powershell
Push-Location back
..\.venv\Scripts\python.exe -X utf8 vt_dogruluk_kontrol.py
Pop-Location
```

Canlı kaynak karşılaştırması (veritabanına yazmaz, kaynak siteye HTTP istekleri yapar):

```powershell
Push-Location back
..\.venv\Scripts\python.exe -X utf8 motas_karsilastir.py
Pop-Location
```

Rapor ve okunan kaynaklar `back/rapor/motas_karsilastirma_*` altında tutulur. Okunamayan sayfa veya sınırlı tarama varsa karşılaştırma tamamlanmış sayılmaz. Eşleşme sonucu yalnız kontrol edilen alanlara aittir.

`motas_farklarini_guncelle.py`, **27 Kasım 2026 tarihli sabit plana** aittir; yeni raporlardaki bütün farkları otomatik uygulayan genel güncelleyici değildir. Varsayılan çalıştırma salt okunur ön kontroldür. Yazma ancak `--uygula` ile yapılır; eski değerler kontrol edilir, etkilenen kayıtların yedeği alınır, işlem sonu kontrolü başarısızsa commit öncesi değişiklikler geri alınır. Güncel veritabanına bu eski planı yeniden uygulamak rutin kurulum adımı değildir.

`sefer_kontrol.py` yalnız `back/veriler/` içindeki 100 ve 253 hatlarının yerel çizelge sayılarını inceler; canlı sefer doğrulaması yapmaz.

## Bilinen Sınırlamalar

- Toplu taşıma verileri kaynak siteden indirilen kayıtları temsil eder; canlı araç veya sefer verisi değildir.
- Haversine mesafesi kuş uçuşudur; yürüyüş yolu, yol geçişi veya erişilebilirlik kontrolü yapılmaz.
- Durak adıyla yapı veya işletme adı aynı olsa bile koordinatları aynı kabul edilmez.
- Otomatik konum türü belirleme kuralları her belirsiz ifadeyi çözemez; gerektiğinde `durak` veya `adres` tercihi verilmelidir.
- Yakın durak adayları yarıçap ve aday sayısıyla sınırlıdır.
- Rota araması doğrudan ve tek aktarmalı seçeneklerle sınırlıdır; birden fazla aktarma ve bütün ağ için en hızlı rota hesabı yapılmaz.
- Konum takibi yalnız ilgili harita ekranı ön plandayken çalışır; arka plan veya kilitli ekran bildirimi yoktur.
- Cihazın bildirdiği doğruluk ve kuş uçuşu yakınlığı, doğru durakta veya yolun doğru tarafında olduğunuzu garanti etmez.
- Haritada güzergâh bölümü kesme yaklaşık durak–çizgi eşleştirmesine dayanır; kaynak geometrisindeki boşluklar ve belirsizlikler korunur.
- Gerçek yolculukta otomatik yaklaşma uyarısı henüz saha testinden geçmemiştir.
- Sefer saatleri hattın başlangıç durağındaki kalkış saatleridir; ara duraktan geçiş saati değildir.
- Aktarmalarda araçların saat açısından birbirine yetişmesi hesaplanmaz.
- Dönüş listesi olmayan hatlar için gidiş sırası ters çevrilerek dönüş üretilmez.
- Nominatim her özel işletme, yapı veya yazım biçimi için sonuç döndürmeyebilir.
- Gemini kota veya servis hataları adres çözümleme akışını kesintiye uğratabilir.
- Mevcut test sonuçları tüm adreslerde, hatlarda ve yük koşullarında aynı başarıyı garanti etmez.

## Planlanan Çalışmalar

- Gerçek yolculukta otomatik yaklaşma ve iki etaplı aktarma uyarılarının saha testi
- Farklı Android cihazlar, konum izinleri ve zayıf ölçüm koşullarının değerlendirilmesi
- Geliştirmede kullanılmamış adres ve rota örnekleriyle bağımsız değerlendirme
- Doğal dil uçlarının yanıt süresinin iyileştirilmesi
- Eşzamanlı yük ve kaynak tüketimi ölçümleri
- Üretim API adresi, HTTPS ve bağımsız mobil dağıtımın hazırlanması
- Gereksinime göre arka plan takibi ve sistem bildirimlerinin ayrıca tasarlanması

## Veri Kaynakları ve Atıf

- [MOTAŞ Hatlar](https://motas.com.tr/ulasim/hatlar)
- Adres araması: OpenStreetMap Nominatim
- Harita verisi: © OpenStreetMap contributors
- [OpenStreetMap telif ve lisans bilgileri](https://www.openstreetmap.org/copyright)

Nominatim kullanımı sırasında istekler sınırlandırılır ve sonuçlar önbelleğe alınır.

## Geliştiren

Asel Ünlü — İnönü Üniversitesi, Bilgisayar Mühendisliği


## Klas?r D?zeni

- `back/`: FastAPI, Python ara?lar?, SQL dosyalar? ve backend testleri.
- `mobil/`: Flutter uygulamas? ve Flutter testleri.
- `.venv/`: Proje k?k?ndeki Python sanal ortam?.

A?a??daki kurulum ve ?al??t?rma ?rnekleri proje k?k?nden ba?lat?l?r. Backend komutlar?nda `Push-Location back` ilgili klas?re ge?er; `Pop-Location` proje k?k?ne d?ner.
