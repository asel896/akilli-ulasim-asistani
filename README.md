# Akıllı Ulaşım Asistanı

Malatya için LLM destekli adres çözümleme ve mobil toplu taşıma yönlendirme asistanı bitirme projesidir.

Projenin amacı, kullanıcının doğal dille yazdığı yolculuk isteğinden başlangıç ve hedef bilgilerini çıkararak uygun durak ve toplu taşıma hattını bulmasına yardımcı olmaktır.

FastAPI backend'i ile Flutter arayüzü entegre edilmiştir. Doğrudan ve tek aktarmalı rota araması, aday yer/durak seçimi, aynı adlı durakları birlikte değerlendirme, harita üzerinde yolculuk bölümü gösterimi ve kullanıcı tarafından başlatılan ön plan konum takibi geliştirilmiştir.

Android telefonda konum alma, mesafe gösterimi, deneme ekran uyarısı ve titreşim doğrulanmıştır. USB bağlantısı olmadan mobil internet üzerinden rota ve harita erişimi de denenmiştir. Otomatik yaklaşma uyarısı kontrollü konum akışıyla test edilmiştir; gerçek yolculukta otomatik yaklaşma uyarısının saha testi henüz yapılmamıştır. Proje geliştirme ve doğrulama aşamasındadır.

Bu belgedeki son durum: **14 Aralık 2026**. Önceki değerlendirmeler aşağıda tarihsel sonuçlar olarak korunmuştur.

## Tamamlanan Çalışmalar

### Veri toplama ve veritabanı

- MOTAŞ hat listesinden 124 farklı hat bağlantısı toplandı.
- Hatların kaynakta mevcut gidiş ve dönüş durak listeleri indirildi.
- Durak kodları, adları, sıraları ve koordinatları okundu.
- Veriler JSON dosyalarına kaydedildi ve PostgreSQL'e aktarıldı.
- Güzergâh varyantları ve sıralı koordinat noktaları aktarıldı.
- Veri yapısı, koordinat aralıkları ve kaynakla tutarlılık kontrol edildi.
- Gün ve yön bazındaki sefer saatleri veritabanına aktarıldı.
- Karşılaştırma raporundan kontrollü toplu güncelleme aracı geliştirildi.
- Kaynaktaki eksik veya yalnız koddan oluşan durak adlarının mevcut anlamlı adları ezmesi engellendi.
- Altı durağın eksik adı, geçmiş kaynaklardaki son bilinen adlarla tamamlandı; önceki değerler ve kaynak bilgileri kayıt altında tutuldu.
- Veritabanı bağlantısına, mevcut `DB_*` ayarları korunarak `DATABASE_URL` desteği eklendi. Sunucuya taşıma henüz yapılmadı.

### Adres çözümleme ve koordinat arama

- Gemini ile doğal dildeki yolculuk isteklerinden başlangıç ve hedef bilgileri çıkarıldı.
- Sonuçlar yapılandırılmış JSON olarak sunuldu.
- Türkçe karakter, yazım hatası, kısaltma ve birleşik–ayrı yazım farklılıkları için durak eşleştirmesi geliştirildi.
- Birden fazla eşleşmede aday duraklar ve eşleşme türleri gösterildi.
- Eksik veya fazla genel konum bilgilerinde açıklayıcı yanıtlar hazırlandı.
- Durak eşleşmelerinde veritabanındaki koordinatlar kullanıldı.
- Açık adresler için OpenStreetMap Nominatim ile koordinat araması eklendi.
- Yapı ve işletme adresleriyle aynı adlı otobüs durakları ayrı seçenekler olarak sunuldu.
- Açıkça durak istendiğinde, bulunamayan durağın yerine adres koordinatı kullanılmaması sağlandı.
- API kota hataları ele alındı ve adres değerlendirme testlerinin kaydedilmiş sonuçlardan devam ettirilmesi sağlandı.
- Sayıyla ve yazıyla belirtilen sıra sayıları ortak biçime dönüştürüldü; Türkçe karakter farklılıklarıyla birlikte değerlendirildi.
- Birden fazla yazım hatası içeren sorgular için kontrollü öneri aşaması eklendi. Benzer yerler otomatik seçilmeden kullanıcı onayına sunuldu.
- Genel yer araması, her yeni yer için koda özel kayıt eklemek yerine yerel katalog ve harita kaynağındaki adayları birlikte değerlendirecek şekilde geliştirildi.
- Harita sonuçları Malatya kapsamı, koordinat geçerliliği, ad ve sayı uyumu açısından kontrol edildi.
- Yer adaylarının açık adresleri seçim ekranına eklendi.
- Harita kaynağından alınan yerler kaynak kimlikleriyle veritabanında saklandı. Tekrarlanan kayıtlarda aynı kaynak kimliği kullanılarak güncelleme yapıldı.
- Kullanıcının seçtiği yer veya durak kimliği sonraki rota isteğinde korundu; hedef seçimi sırasında cihazdan alınan başlangıç konumunun kaybolması engellendi.
- Sonuç bulunamaması ile dış servis veya veritabanı hatası birbirinden ayrıldı.
- Doğal dil çözümleme istemi, kullanıcının özgün yer yazımını koruyacak şekilde düzenlendi. Yazım düzeltmesinin kullanıcı onayını atlamasına yol açan davranış incelenip düzeltildi.
- Birden fazla durak bulunduğunda adayların yanıttan kaybolması giderildi. Adaylar, seçilmiş duraklar yerine `durak_onerileri` alanında kullanıcı seçimine sunuldu.
- Yer kataloğunda bulunan bir yerin harita konumu doğrulanamadığında, otomatik aramada mevcut durak adaylarının kullanıcıya sunulması sağlandı. Durak koordinatı bina koordinatı olarak kullanılmadı.
- Aynı adlı farklı duraklar için kullanıcıya “Bu duraklarla rota ara” seçeneği eklendi. Kullanıcı bu seçeneği onayladığında gruptaki durak kodları birlikte değerlendirilir; belirli bir durak seçildiğinde yalnız seçilen kod kullanılır.
- Durak grubu seçiminin tekrar aramada ve cihazdan alınan başlangıç konumuyla birlikte korunması sağlandı.

### Backend ve rota algoritması

- Haversine formülüyle koordinata yakın duraklar bulundu.
- Duraklar kuş uçuşu mesafelerine göre sıralandı.
- Duraktan geçen hatlar, yön ve durak sırasıyla sorgulanabilir hâle getirildi.
- Hatların gidiş ve dönüş durakları ayrı listelerle sunuldu.
- Başlangıç ve hedef koordinatlarının çevresindeki aday duraklar arasında doğrudan hat araması eklendi.
- Doğrudan seçenek bulunmadığında tek aktarmalı seçeneklerin değerlendirilmesi sağlandı.
- Rota eşleştirmesinde aynı hat, aynı yön ve biniş sırasının inişten önce olması koşulları kullanıldı.
- Doğal dilde adres çözümleme ile yakın durak ve rota araması birleştirildi.
- Mevcut `/yol-tarifi` ucunda doğrudan ve tek aktarmalı seçenekler sunuldu.
- Yakın aktarma durakları arasındaki yaklaşık mesafeler ve seçilen güne ait hat kalkış saatleri gösterildi.
- Başlangıçla aynı adı taşımayan başka bir duraktan binilen seçenekler ayrıca işaretlendi.
- Tüm hatların birlikte değerlendirildiği örneklemli ağ kontrolü eklendi.
- Sonuç bulunamayan örnekler için motorun arama yönteminden bağımsız doğrudan ve tek aktarmalı bağlantı kontrolü hazırlandı.
- Kullanıcının seçtiği aynı adlı durak gruplarının başlangıç veya hedef adayı olarak birlikte kullanılabilmesi sağlandı.
- Durak gruplarında kodların varlığı ve ad uyumu kontrol edildi; farklı adlı veya farklı numaralı durakların tek grup olarak kabul edilmesi engellendi.
- Belirli durak koduyla yapılan seçimler korundu; aynı adlı diğer duraklar bu seçime kendiliğinden eklenmedi.

### Yer kataloğu, mobil arayüz ve harita

- `yerler` ve `yer_adlari` tablolarıyla yerel yer adı ve alternatif ad kataloğu eklendi.
- Belirsiz yer ve durak eşleşmeleri kullanıcıya seçim penceresinde sunuldu.
- Elle girilen katalog koordinatları doğrulanmış konum kabul edilmedi; gerektiğinde Nominatim veya kullanıcı tarafından seçilen durak kullanıldı.
- Geniş yerlerin harita alan sınırları mevcutsa alan içindeki duraklar değerlendirildi.
- Alan içindeki duraklarla birlikte uygun yakın çevre duraklarının değerlendirilmesi sağlandı.
- Flutter arayüzünde doğrudan/tek aktarmalı rota kartları, alternatif biniş ve iniş durakları gösterildi.
- Başlangıçla aynı adı taşımayan başka bir duraktan binilen rotalar ayrı bir açılır bölümde gösterildi.
- OpenStreetMap üzerinde başlangıç, biniş, aktarma, iniş ve hedef işaretleri gösterildi.
- Durak sıraları ve güzergâh geometrisiyle yaklaşık eşleştirilebilen biniş–iniş bölümleri renkli çizildi. Bölüm doğrulanamadığında tam hat yönü gri gösterildi.
- Ring hatlarda kaynak çizgisinin farklı başlangıç noktaları ele alındı; birleştirme boşlukları yapay çizgiyle kapatılmadı ve kullanıcıya açıklandı.
- Harita çiziminde dünya tekrarı nedeniyle oluşan assertion hatası giderildi ve güzergâh çizgisinin görünmesi doğrulandı.
- Harita ekranındaki düzen ve bileşen kimlikleri düzenlenerek yolculuk takibinin ekran güncellemeleri sırasında durumunu koruması sağlandı.
- Mobil API adresi ortak ayara taşındı ve derleme sırasında `API_URL` ile verilebilir hâle getirildi.
- Geçici HTTPS tüneli kullanılarak USB olmadan mobil internet üzerinden rota ve güzergâh erişimi doğrulandı.
- Android telefonda başlangıç ve hedef duraklarının seçilmesi, seçilen kodların korunması ve seçim sonrası rota üretilmesi kontrol edildi.
- Aynı adlı hedef duraklarını birlikte değerlendirme seçeneği telefonda denendi.
- Son harita denemesinde 17A / gidiş yolculuk bölümü ve takip hedefinde 11028 – Battalgazi Erkek Yurdu gösterildi.

### Konum ve yolculuk takibi

- Kullanıcı izniyle cihazdan başlangıç konumu alındı; ölçüm zamanı ve bildirilen doğruluk gösterildi.
- Başlangıç konumu 60 saniyeden eskiyse yeniden ölçüm istendi.
- Harita ekranında kullanıcı başlatınca konum akışı dinlendi; izlenen durağa kuş uçuşu mesafe gösterildi.
- Takip sırasında alınan konum harita üzerinde gösterildi.
- Yaklaşma için en fazla 15 saniyelik, bildirilen doğruluğu en fazla 150 m olan ölçümler değerlendirildi. Mesafe ile doğruluk değerinin toplamı 250 m içinde olmalı; en az 3 saniye arayla iki farklı güncel ölçümle doğrulanmalıdır.
- Bir etap için yaklaşma uyarısı bir kez üretilir. Aktarmada önce aktarma için iniş, kullanıcı ikinci etabı başlatınca son iniş durağı izlenir.
- Desteklenen Android cihazda süreli titreşim kullanıldı; Samsung SM A556E üzerinde deneme uyarısında titreşim doğrulandı.
- Ekrandan çıkınca, uygulama arka plana geçince veya güvenilir ölçüm 30 saniye boyunca gelmezse takip durdurulur. Arka plan/ekran kilitli takip servisi yoktur.
- Eski veya doğruluğu düşük ölçümlerin yaklaşma uyarısı üretmediği ve ardından gelen iki güvenilir yakın ölçümle uyarının çalıştığı otomatik testlerle doğrulandı.
- Farklı aktarma ve son iniş durakları kullanılarak her etabın yalnız kendi hedefinde uyarı verdiği ve ikinci etabın kullanıcı tarafından başlatıldığı kontrollü konum akışıyla doğrulandı.
- Konum akışı hata verdiğinde veya kapandığında takibin durması ve kullanıcı tarafından yeniden başlatılabilmesi kontrollü akış testleriyle doğrulandı.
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

İlk incelemede 37 hattın dönüş durak listesi boştur. Bunların 36'sında kaynak güzergâh başlığı RİNG, 100 kodlu hatta ise GÖREVLİ olarak tanımlanmıştır. Boş dönüş listelerinden yapay dönüş güzergâhı üretilmemiştir.

100 ve 253 kodlu hatların incelenen kaynak çizelgelerinde sefer saati bulunmamıştır.

Bu kontroller verilerin güncelliğini veya sahadaki doğruluğunu garanti etmez. Koordinatlar için yapılan ilk kontrol sayısal geçerlilik ve aralık kontrolüdür. Yukarıdaki sayılar ilk aktarımın sonuçlarıdır; sonraki güncellemelerden sonra alınmış güncel veritabanı sayımı değildir.

### 27 Kasım 2026 MOTAŞ karşılaştırması ve güncellemesi

124 hattın tamamı karşılaştırıldı; ilk karşılaştırmada 19 ortak hattı etkileyen farklar bulundu. Etkilenen kayıtlar yedeklenerek 3 durak adı, 1 durak koordinatı ve 7 hat/yön listesi güncellendi. Hat–durak bağlantısı **10.320** oldu; benzersiz durak sayısı **3.820** olarak kaldı.

Güncelleme sonrası gerçek durak sıralarıyla 10.530 rota motoru denemesinde hata bulunmadı. Hiçbir hatta bağlı olmayan `10362` ve `11726` kodlu iki durak uyarı olarak korundu; silinmedi.

Son karşılaştırma `KONTROL_EDILEN_ALANLAR_AYNI` sonucunu verdi. Bu sonuç, **o çalıştırmada** karşılaştırılan hat bilgileri, durak kodları/sıraları/adları ve 1 m eşikle koordinatlar içindir. Sefer saatleri, güzergâh çizgileri, yürünebilirlik ve canlı hizmet karşılaştırılmadı. İlk aktarımın 211 güzergâh/110.069 nokta sayısı, bu çizgilerin daha sonra güncel kaynakla yeniden eşleştiğini kanıtlamaz.

### Eksik durak adlarının tamamlanması

Kaynakta bazı durakların yalnız kod veya `DK` önekli kodla adlandırıldığı görüldü. Altı durağın adı geçmiş kaynaklardaki son bilinen adlarla tamamlandı.

Önceki ad, yeni ad, kaynak adresi ve işlem zamanı `durak_ad_gecmisi` tablosunda saklandı. Bu işlemde koordinatlar ve hat–durak sıraları değiştirilmedi.

Tamamlanan adlar güncel sahada doğrulanmış adlar olarak değerlendirilmemelidir. Güncelleme aracına, kaynaktaki eksik adların mevcut anlamlı adları ezmesini engelleyen koruma eklendi.

### 13 Aralık 2026 veritabanı kontrolü

Salt okunur veritabanı işlemiyle alınan güncel sayımlar:

| Kontrol | Sonuç |
|---|---:|
| Durak | 3.830 |
| Hat | 124 |
| Hat–durak bağlantısı | 10.228 |
| Güzergâh | 211 |
| Güzergâh noktası | 110.069 |
| Gerçek durak sıralarıyla motor denemesi | 10.438 |
| Durak listesi olmayan yön | 37 |
| Kontrol edilen kurallarda hata | 0 |
| Hiçbir hatta bağlı olmayan durak | 53 |

Hiçbir hatta bağlı olmayan 53 durak uyarı olarak raporlandı ve silinmeden korundu. Boş yön listesi tek başına hata kabul edilmedi.

Bu sonuç, veritabanı yapısının ve kontrol edilen sıra kurallarının tutarlılığına ilişkindir. Güncel MOTAŞ hizmetiyle yeni bir karşılaştırma yapıldığı veya verilerin sahada doğrulandığı anlamına gelmez.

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
- Shapely
- Flutter / Dart ve `material_ui`
- `flutter_map`, `latlong2`, `geolocator`, `vibration`, `http`, `url_launcher`
- Geliştirme denemelerinde Cloudflare Tunnel

## Klasör Düzeni

- `back/`: FastAPI, Python araçları, SQL dosyaları ve backend testleri.
- `mobil/`: Flutter uygulaması ve Flutter testleri.
- `.venv/`: Proje kökündeki Python sanal ortamı.

Kurulum ve çalıştırma örnekleri proje kökünden başlatılır. Backend komutlarında `Push-Location back` ilgili klasöre geçer; `Pop-Location` proje köküne döner. Flutter komutları `mobil` klasöründe çalıştırılır.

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

Bu veritabanında `back/schema.sql` ve ardından `back/yer_katalogu.sql` dosyalarını çalıştırın. `back/schema.sql` sefer saatleri tablosunu da içerir; `back/sefer_saatleri.sql` aynı tabloyu ayrı kurmak için korunmuştur ve `IF NOT EXISTS` kullanır.

SQL dosyaları tablo yapısını oluşturur; hat/durak verilerinin aktarılması ayrıca gerekir. Yerel veritabanında sonradan yapılan veri düzeltmeleri GitHub'a kod gönderilmesiyle başka kurulumlara otomatik aktarılmaz.

### 4. Bağlantı ayarları

Backend'in okuduğu `back/.env` dosyasını oluşturup kendi bilgilerinizi girin:

```dotenv
DB_HOST=localhost
DB_PORT=5432
DB_NAME=akilli_ulasim
DB_USER=postgres
DB_PASSWORD="kendi_sifreniz"
GEMINI_API_KEY=kendi_gemini_api_anahtariniz
```

`db.py`, `DATABASE_URL` tanımlı ve boş değilse veritabanı bağlantısı için bu değeri kullanır. Aksi durumda mevcut `DB_*` ayarları kullanılır.

`.env` dosyası Git tarafından takip edilmez. Gerçek API anahtarlarını, bağlantı URL'lerini ve veritabanı parolalarını GitHub'a yüklemeyin.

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

- API: [http://127.0.0.1:8000](http://127.0.0.1:8000)
- Swagger: [http://127.0.0.1:8000/docs](http://127.0.0.1:8000/docs)
- OpenAPI: [http://127.0.0.1:8000/openapi.json](http://127.0.0.1:8000/openapi.json)

Bu komut geliştirme sunucusunu başlatır. Uygulamayı kullanırken sunucunun çalıştığı terminal açık kalmalıdır.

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

Genel harita aramasıyla bulunan yerler ayrıca kaynak kimlikleriyle saklanır. Her yeni yer için bu yükleyiciye özel kayıt eklemek gerekmez.

## Veritabanı Yapısı

- `hatlar`: Hat kodu, adı, sayfa kimliği ve diğer hat bilgileri.
- `duraklar`: Durak kodu, adı ve koordinatları.
- `hat_duraklar`: Hatların yönlere göre sıralı durak ilişkileri.
- `guzergahlar`: Hatların güzergâh varyantları, kaynak yönleri ve diğer güzergâh bilgileri.
- `guzergah_noktalari`: Her güzergâhın sıralı koordinat noktaları.
- `sefer_saatleri`: Hat, gün ve yön bazında kalkış saatleri ve açıklamalar.
- `yerler`: Yer adı, türü, koordinatı, varsa alanı ve kaynak kimliği.
- `yer_adlari`: Yer kayıtlarının alternatif adları ve kısaltmaları.
- `yer_harita_kayitlari`: Harita kaynağındaki nesne türü/kimliği, bulunan adres ve alınma zamanı.
- `durak_ad_gecmisi`: Eksik adları tamamlama işleminde tutulan önceki/yeni durak adları ve kaynak bilgileri. Bu tablo yerel veri düzeltmesi sırasında oluşturulmuştur.

Hatların kaynak aktiflik ve kategori bilgileri de saklanmaktadır.

İlk incelemede güzergâh başlıklarına göre 36 hat ring, 1 hat görevli olarak sınıflandırılmış; diğer 87 hat belirsiz bırakılmıştır. Bu sınıflandırma, yolcu kullanımına uygunluk doğrulaması değildir.

Aynı durak, bir güzergâhta farklı sıralarda tekrar bulunabilir.

## API Uçları

| Yöntem | Uç | İşlev |
|---|---|---|
| GET | `/` | API ana sayfası |
| GET | `/saglik` | Uygulamanın yanıt verdiğini kontrol eder |
| POST | `/adres-coz` | Başlangıç ve hedefi çözümler; durak, adres koordinatı veya seçim adayları döndürür |
| POST | `/geocode` | Verilen adresi Nominatim ile koordinata dönüştürür |
| POST | `/yol-tarifi` | Durak eşleşmelerinden doğrudan veya tek aktarmalı seçenekler arar |
| GET | `/duraklar/yakin` | Koordinat çevresindeki durakları mesafeye göre sıralar |
| GET | `/duraklar/{durak_kodu}/hatlar` | Duraktan geçen hatları yön ve sıra bilgisiyle getirir |
| GET | `/hatlar/{hat_kodu}/duraklar` | Hattın gidiş ve dönüş duraklarını sıralı getirir |
| POST | `/rota/koordinat` | İki koordinatın aday durakları arasında doğrudan, yoksa tek aktarmalı seçenek arar |
| POST | `/rota/dogal-dil` | Doğal dil, form alanları veya cihaz başlangıç koordinatından doğrudan/tek aktarmalı rota arar |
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

Belirsiz çözümlemelerde yer ve durak adayları kullanıcıya sunulur. Durak önerileri `durak_onerileri`, yer önerileri `yer_adaylari` alanlarında dönebilir. Kullanıcının seçtiği yer veya durak kimliği sonraki istekte korunur.

`basarili: false` tek başına servis arızası anlamına gelmez; kullanıcı seçimi veya eksik bilginin tamamlanması da gerekebilir. Çözüm türü ve açıklamalar birlikte değerlendirilmelidir.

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

Başlangıç ve hedef form alanları birlikte gönderildiğinde bu alanlar doğrudan kullanılır; LLM ile yeniden yorumlanmaz.

Kullanıcının gerçek koordinatı verilmediğinde, belirtilen durağa erişim mesafesi bilinmediği için ilgili mesafe alanı `null` döner.

### Aynı adlı durak grubuyla rota örneği

Kullanıcı seçim ekranında aynı adlı hedef duraklarını birlikte değerlendirmeyi onayladığında:

`POST /rota/dogal-dil`

```json
{
  "soru": "İnönü Üniversitesi durağından Battalgazi Erkek Yurdu duraklarına nasıl giderim?",
  "baslangic_metni": "İnönü Üniversitesi",
  "hedef_metni": "Battalgazi Erkek Yurdu",
  "baslangic_durak_kodu": "10951",
  "hedef_durak_kodlari": [
    "10947",
    "11028"
  ],
  "baslangic_turu": "durak",
  "hedef_turu": "durak",
  "yaricap_metre": 400,
  "aday_limiti": 10,
  "sonuc_limiti": 15
}
```

Başlangıç grubu için `baslangic_durak_kodlari`, hedef grubu için `hedef_durak_kodlari` kullanılır. Gruplar 2–50 farklı, beş basamaklı durak kodundan oluşmalıdır. Kodların veritabanında bulunması ve durak adlarının grup kurallarına uygun olması gerekir.

Aynı taraf için grup ile tekil durak kodu veya yer kimliği birlikte verilmez. Başlangıç grubu cihaz başlangıç koordinatıyla birlikte kullanılmaz. Hedef grubu seçilirken cihazdan alınan başlangıç koordinatı korunabilir.

Başarılı grup çözümlemesinde `durak_grubu_secildi: true` bilgisi döner. Kullanılacak durak rota kartında gösterilir.

Kullanıcı tek bir durak seçtiğinde yalnız `baslangic_durak_kodu` veya `hedef_durak_kodu` gönderilir; ilgili grup alanı gönderilmez. Aynı adlı diğer duraklar bu seçime kendiliğinden eklenmez.

### Harita geometrisi

Örnek istek:

```text
GET /hatlar/17A/harita-guzergahi?yon=gidis&binis_sirasi=3&inis_sirasi=34
```

`yon`, `gidis` veya `donus` olmalıdır. Biniş ve iniş sıraları birlikte verilir; biniş sırası inişten küçük olmalıdır.

Sıralar verilmezse seçilen yönün tam çizgisi istenir. Bölüm doğrulanamadığında API tam yön geometrisini açıklamayla döndürebilir; bu, doğrulanmış yolculuk bölümü değildir.

`parcalar` ayrı çizilmeli, aradaki kaynak boşluğu düz çizgiyle birleştirilmemelidir.

## Flutter Uygulamasını Çalıştırma

Flutter SDK, Android geliştirme araçları ve bağımlılıklarla uyumlu bir Dart sürümü gerekir. Sürüm koşulu için `mobil/pubspec.yaml` dosyasını esas alın. Proje `material_ui` kullanır; importları otomatik olarak `flutter/material.dart` ile değiştirmeyin.

API'yi önceki bölümdeki komutla ayrı terminalde çalıştırın. Proje kökünden açılan başka terminalde:

```powershell
cd mobil
flutter pub get
flutter analyze
flutter test
flutter run -d chrome --release --web-port 5173
```

Arayüz: [http://localhost:5173](http://localhost:5173). Komutlar `pubspec.yaml` bulunan `mobil` klasöründe çalıştırılmalıdır.

### API adresi ayarı

Rota ve harita istekleri ortak `api_ayarlari.dart` ayarını kullanır.

Varsayılan adres:

```text
http://127.0.0.1:8000
```

Farklı bir backend adresi derleme sırasında verilebilir. `mobil` klasöründe:

```powershell
flutter run --release --dart-define=API_URL=https://BACKEND_ADRESINIZ
```

`BACKEND_ADRESINIZ` yerine erişilebilir gerçek adres yazılmalıdır. Bu ayar derleme zamanında kullanılır; kurulu uygulamanın adresini değiştirmek için yeniden derleme ve yükleme gerekir.

### Android telefonda USB ile deneme

1. Telefonun geliştirici seçeneklerini ve USB hata ayıklamasını açın.
2. USB ile bağlayıp bilgisayarın hata ayıklama iznini telefonda onaylayın.
3. `flutter devices` ile cihaz kimliğini bulun.
4. FastAPI bilgisayarda çalışırken telefonun 8000 portunu bilgisayara yönlendirin.

Windows'ta varsayılan Android SDK konumu için, `mobil` klasöründe yer tutucuyu kendi cihaz kimliğinizle değiştirerek çalıştırın:

```powershell
$cihaz = 'CIHAZ_KIMLIGI'
& "$env:LOCALAPPDATA\Android\sdk\platform-tools\adb.exe" -s $cihaz reverse tcp:8000 tcp:8000
flutter run -d $cihaz --release
```

SDK farklı konumdaysa `mobil/android/local.properties` içindeki `sdk.dir` yolunu kullanın. Bu dosya kişisel ayardır, Git'e eklenmez.

- Varsayılan `127.0.0.1:8000` adresi gerçek telefonda USB port yönlendirmesiyle bilgisayardaki API'ye ulaşır. USB yeniden bağlandıktan sonra yönlendirme komutunu tekrarlamak gerekebilir.
- Konum izninde “Uygulamayı kullanırken” ve mümkünse “Kesin konum” seçilir; izin verilmesi konum doğruluğu garantisi değildir.
- Android manifestinde internet, yaklaşık/kesin konum ve titreşim izinleri tanımlıdır. Yerel HTTP denemesi için açık olan `usesCleartextTraffic` ayarı üretim dağıtımı için HTTPS ve uygun ağ güvenliği yapılandırmasıyla yeniden ele alınmalıdır.
- Bu kurulum bilgisayarda çalışan API'ye bağlı bir geliştirme denemesidir; bağımsız dağıtılmış mobil hizmet değildir.
- Mobil kod değiştiğinde uygulama yeniden derlenip telefona yüklenmelidir. Yalnız backend değiştiğinde API'nin güncel kodla çalışması gerekir.

### USB olmadan mobil internet üzerinden deneme

Geliştirme sırasında bilgisayardaki API'ye geçici Cloudflare HTTPS tüneli üzerinden erişildi. Uygulama tünel adresi `API_URL` olarak verilerek derlendi.

USB çıkarılıp telefonun Wi-Fi bağlantısı kapatılarak mobil internet üzerinden yeni rota araması ve harita geometrisi erişimi doğrulandı.

Bu kullanımda:

- Bilgisayarın internete bağlı ve açık olması gerekir.
- Backend ve tünel işlemleri açık kalmalıdır.
- Geçici tünel yeniden başlatıldığında adres değişebilir; yeni adresle uygulamanın tekrar derlenmesi gerekir.
- Tünel adresini bilenler API'ye erişebilir; deneme bitince tünel kapatılmalıdır.
- Geçici tünel kullanımı kalıcı sunucu dağıtımı değildir.

Kalıcı backend ve veritabanı dağıtımı projenin sonraki aşamasına bırakılmıştır.

### Kullanım

Başlangıç ve hedef girilir veya “Konumumu kullan” seçilir; “Rota bul” ile seçenekler listelenir.

Belirsizlik varsa aday seçilir. Bina/kurum ile aynı adlı durak ayrı seçenekler olarak gösterilebilir. Yazım önerileri kullanıcı onayı gerektirir.

Aynı adlı birden fazla durak varsa “Bu duraklarla rota ara” seçeneğiyle sunulan grup birlikte değerlendirilebilir. Kullanıcının durak kodlarını bilmesi gerekmez. Kullanılacak biniş ve iniş durakları rota kartında gösterilir. Tek bir durak seçildiğinde yalnız o kod kullanılır; diğer aynı adlı duraklar seçime kendiliğinden eklenmez.

Örneğin Battalgazi Erkek Yurdu için 10947 ve 11028 kodlu durakların birlikte değerlendirilmesi, yalnız bir yön durağıyla arama yapılmasından kaynaklanan gereksiz aktarma sonuçlarını önleyebilir. Bu davranış bütün sorgularda aktarmasız veya en hızlı rota bulunacağını garanti etmez.

Başlangıçla aynı adı taşımayan başka bir duraktan binilen rotalar “Başka duraktan binilen seçenekler” bölümünde gösterilir. Bu seçeneklerde durağa erişim gerekebilir; yürüyüş yolu doğrulanmaz.

“Haritada göster” ekranında “Araca bindim, takibi başlat” ile ilgili iniş durağı izlenir. “Uyarıyı dene” yalnızca deneme uyarısıdır; otomatik yaklaşmanın çalıştığını kanıtlamaz. “Takibi bitir” ölçümleri durdurur.

Chrome Sensors denemesinde eski zaman damgalı konumlar gözlenmiştir; uygulama bu ölçümleri reddeder. Normal kullanıma dönerken Sensors konumunu “No override” yapın. Simülasyonu çalıştırmak için gerçek ölçümlerin güncellik kontrolü kaldırılmamalıdır.

## Test Sonuçları

### Güncel yazılım ve cihaz kontrolleri

14 Aralık 2026 itibarıyla son paylaşılan çalıştırmalar ve cihaz denemeleri:

| Kontrol | Sonuç / kapsam |
|---|---|
| Flutter statik analiz | Son bildirilen analizde `No issues found` |
| Flutter test paketi | 45 test geçti |
| Yolculuk takibi testleri | 11 test geçti; 45 Flutter testinin içinde yer alır |
| Mobil durak grubu seçimi | 3 test geçti; 45 Flutter testinin içinde yer alır |
| Seçili backend test grubu | 54 test geçti |
| Backend durak grubu testleri | 6 test geçti; 54 testlik grubun içinde yer alır |
| Genel yer araması regresyonları | 10 test geçti; 54 testlik grubun içinde yer alır |
| Çoklu durak adayı regresyonları | 2 test geçti; 54 testlik grubun içinde yer alır |
| 20 sorguluk geliştirme değerlendirmesi | Düzeltme sonrası çalıştırmadaki yanıtlar belirlenen davranış beklentilerini karşıladı |
| Gerçek Android cihaz | Konum alma, mesafe gösterimi, takip başlatma/durdurma, ekran deneme uyarısı ve fiziksel titreşim denendi |
| Mobil durak seçimi | Başlangıç ve hedef adaylarının sunulması ve seçilen kodların korunması doğrulandı |
| Aynı adlı hedef durakları | Kullanıcının seçtiği durak grubuyla aktarmasız seçenekler gösterildi |
| Harita ekranı | 17A / gidiş yolculuk bölümü mavi çizildi; takip hedefinde 11028 – Battalgazi Erkek Yurdu gösterildi |
| USB olmadan bağlantı | Mobil internet üzerinden rota ve harita erişimi doğrulandı |
| Otomatik yaklaşma | Kontrollü konum akışında tek uyarı ve dinlemenin kapanması doğrulandı |
| Etap hedeflerinin ayrılması | Farklı aktarma ve son iniş duraklarıyla kontrollü akışta doğrulandı |
| Konum akışı hatası veya kapanması | Takibin durması ve kullanıcı tarafından yeniden başlatılabilmesi kontrollü akışta doğrulandı |
| Gerçek yolculukta otomatik yaklaşma | Henüz saha testiyle doğrulanmadı |

Genel yer araması regresyonları; bina ve durak adaylarının ayrı sunulmasını, açık durak aramasında gereksiz harita sorgusu yapılmamasını, seçilen yer kimliğinin korunmasını, elle girilmiş koordinatların doğrulama akışını atlamamasını, servis hatalarının ayrılmasını, yazım önerilerinin kullanıcı onayı gerektirmesini ve eksik kaynak adlarının mevcut durak adlarını bozmamasını kapsar.

Çoklu durak adayı regresyonları; bulunan adayların kodları ve koordinatlarıyla seçim yanıtında korunmasını, numaralı aynı adlı adayların kaybolmamasını ve seçim öncesinde kesin durak olarak kullanılmamasını kapsar. Bu testlerde eşleştiricinin bulduğu adaylar kontrollü test verisi olarak sağlanır.

Backend durak grubu testleri şu davranışları kapsar:

- Aynı adlı durakların kod ve koordinatlarının korunması
- Geçersiz grup girdilerinin veritabanı sorgusundan önce reddedilmesi
- İstenen kodlardan biri bulunamadığında grubun eksiltilerek kullanılmaması
- Farklı adlı durakların aynı grupta kabul edilmemesi
- Adlarında farklı numaralar bulunan durakların aynı grupta kabul edilmemesi
- Veritabanı hatasının servis hatası olarak bildirilmesi

Mobil durak grubu seçim testleri şu davranışları kapsar:

- Hedef grubundaki iki kodun birlikte gönderilmesi ve cihazdan alınan başlangıç konumunun korunması
- Tekrar rota arandığında grup seçiminin korunması
- Gruptan sonra belirli bir iniş durağı seçildiğinde grup yerine yalnız seçilen kodun gönderilmesi ve sonraki aramada korunması

Yolculuk takibi dosyasındaki 11 test şu davranışları kapsar:

- Kullanıcı başlatmadan konum akışının dinlenmemesi
- Tek yakın ölçümün uyarı için yeterli olmaması, ikinci uygun ölçümle uyarı verilmesi ve akışın kapanması
- Ekran kapanınca dinlemenin iptal edilmesi
- Uygulama arka plana geçince takibin durması
- Aktarma sonrasında ikinci etabın kendiliğinden başlamaması
- 30 saniye güvenilir ölçüm alınamazsa takibin durması
- Eski ölçümlerin uyarı üretmemesi ve ardından güvenilir ölçümlerle takibin devam etmesi
- Doğruluğu düşük ölçümlerin uyarı üretmemesi ve ardından güvenilir ölçümlerle takibin devam etmesi
- Farklı aktarma ve son iniş duraklarıyla her etabın yalnız kendi hedefinde uyarı vermesi
- Konum akışı hata verdiğinde takibin durması ve yeniden başlatılabilmesi
- Konum akışı kapandığında takibin durması ve yeniden başlatılabilmesi

Bu testlerde konum akışı, saat ve titreşim çağrısı kontrollü olarak sağlanır. Fiziksel titreşim ayrıca Android telefonda denendi. Kontrollü akışın başarılı olması, gerçek yolculuktaki uyarı zamanının sahada doğrulandığı anlamına gelmez.

Android telefondaki son harita denemesinde 17A / gidiş yolculuk bölümü gösterildi ve takip hedefinin seçilen 11028 kodlu durak olduğu görüldü. Bu gözlem, çizginin gerçek güzergâhla uyumunun veya hareket hâlindeki yaklaşma uyarısının doğrulandığı anlamına gelmez.

Alt grupların test sayıları toplam paketlere dahildir; birbirine eklenmez. Aşağıdaki eski adres ve performans ölçümleri önceki sürümlerin tarihsel sonuçlarıdır; son sürümün yeniden ölçümü değildir.

### 13 Aralık 2026 adres ve seçim değerlendirmesi

Beklentileri API çağrılarından önce kaydedilen 20 sorguluk bir geliştirme seti hazırlandı. Set şu durumları kapsar:

- Açık durak kodları
- Başlangıç ve hedefin cümlede farklı sırayla bulunması
- Türkçe karaktersiz tam durak adları
- Numaralı durakların ayrılması
- Aynı adlı farklı durak kodlarının korunması
- Yazım hatalarında aday ve onay sunulması
- Eksik başlangıç veya hedefin uydurulmaması
- Belirsiz adlarda rastgele seçim yapılmaması

İlk çalıştırmada 20 isteğin tamamı HTTP 200 döndü; ancak 12 sorguda adayların sunulmasına ilişkin beklentiler karşılanmadı. Birden fazla durak bulunduğunda adayların yanıt listelerine aktarılmadan netleştirme mesajı döndüğü görüldü.

Bu durum düzeltildikten sonra aynı set ayrı bir çalıştırmada tekrar değerlendirildi. İkinci çalıştırmada 20 yanıtın tamamı incelenen davranış beklentilerini karşıladı. İlk çalıştırmanın sonuçları korunarak ikinci sonuçlar ayrı klasöre kaydedildi.

Android telefonda aday seçimi ayrıca denendi. Başlangıç için 10013, hedef için 10019 seçildiğinde iki kodun da korunduğu ve rota üretildiği görüldü.

Bu set geliştirme sırasında kullanılıp düzeltme sonrasında tekrar çalıştırılmıştır. Sonuç, bağımsız sorgulardaki genel başarı oranı veya rota doğruluğu ölçümü olarak yorumlanmamalıdır. Değerlendirme aracı ham yanıtları kaydeder; davranış uygunluğu incelemeyle değerlendirilmiştir.

### 13 Aralık 2026 örneklemli rota ağı kontrolü

Tüm uygun hatların birlikte rota motoruna verildiği 30 deneme çalıştırıldı.

| Sonuç türü | Deneme sayısı |
|---|---:|
| Doğrudan rota | 10 |
| Tek aktarmalı rota | 10 |
| Seçenek bulunamadı | 10 |
| Kontrol edilen kurallarda hata bulunan deneme | 0 |

Dönen seçeneklerde şu koşullar kontrol edildi:

- Biniş durağının başlangıç adaylarından olması
- İniş durağının hedef adaylarından olması
- Hat ve yönün veritabanında bulunması
- Biniş ve iniş kodlarının bildirilen sıralarla uyuşması
- Her etapta binişin inişten önce olması
- Aynı durağa yolculuk üretilmemesi
- Doğrudan bağlantı varken tek aktarmalı sonuca düşülmemesi
- Aktarmalı seçeneklerin iki farklı hat kullanması
- Aktarma duraklarının 150 m kuş uçuşu sınırında olması
- Bildirilen aktarma mesafesinin bağımsız hesapla uyuşması

Her denemede en fazla 10 dönen seçenek incelendi. Bütün rota seçeneklerinin veya alternatif durak listelerinin tamamının doğrulandığı iddia edilmez.

### Sonuç bulunamayan rotaların bağımsız kontrolü

Örneklemli ağ kontrolünde seçenek bulunamayan 10 deneme ayrıca incelendi.

Bağımsız arama, aynı başlangıç/hedef aday kümeleri için gerçek durak sıralarından geçerli etapları çıkardı. Motorun mekânsal hücreleme yöntemini kullanmadan aktarma durak çiftlerini karşılaştırdı.

Güncel veriyle motor da yeniden çalıştırıldı. On örneğin tamamında hem motor hem bağımsız arama doğrudan veya tek aktarmalı bağlantı bulamadı; uyuşmazlık sayısı sıfır oldu.

Bu sonuç yalnız seçilen aday kümeleri, mevcut durak sıraları, görevli hatların hariç tutulması ve 150 m kuş uçuşu aktarma sınırı içindir. Daha uzaktaki duraklara yürüyerek erişim, iki veya daha fazla aktarma, sefer uyumu ve yürünebilirlik değerlendirilmez.

Bu 10 örnek, 30 denemelik ağ kontrolünün alt kümesidir; toplam deneme sayısına tekrar eklenmez.

### Adres çözümleme ve durak eşleştirme: tarihsel ölçüm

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

Bu set geliştirme sırasında tekrar kullanılmıştır. Sonuçlar bağımsız ve daha önce görülmemiş sorgulardaki başarıyı göstermez. Sonraki seçim akışı değişikliklerinden sonra bu 100 sorguluk ölçüm yeniden yapılmış değildir.

### Koordinat doğruluğu: tarihsel ölçüm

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

### Backend performansı: tarihsel ölçüm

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

### Birim ve widget testleri

Aşağıdaki birim/widget testleri için çalışan FastAPI veya canlı Gemini gerekmez. Python bağımlılıklarının kurulmuş olması gerekir.

Önceden kullanılan rota, geometri ve seçim testleri, proje kökünden:

```powershell
Push-Location back
..\.venv\Scripts\python.exe -m unittest test_rota_guvenilirligi test_guzergah_kesme test_harita_guzergahi test_konum_onerileri test_secili_konum_rotasi -v
Pop-Location
```

14 Aralık'ta 54 testin geçtiği seçili backend grubu:

```powershell
Push-Location back
..\.venv\Scripts\python.exe -m unittest test_durak_grubu test_durak_aday_regresyonu test_genel_yer_regresyonu test_rota_guvenilirligi test_konum_onerileri test_secili_konum_rotasi -v
Pop-Location
```

Yalnız backend durak grubu testleri:

```powershell
Push-Location back
..\.venv\Scripts\python.exe -m unittest test_durak_grubu -v
Pop-Location
```

Yalnız genel yer araması regresyonları:

```powershell
Push-Location back
..\.venv\Scripts\python.exe -m unittest test_genel_yer_regresyonu -v
Pop-Location
```

Yalnız çoklu durak adayı regresyonları:

```powershell
Push-Location back
..\.venv\Scripts\python.exe -m unittest test_durak_aday_regresyonu -v
Pop-Location
```

Bu regresyon testlerinde dış servis ve veritabanı işlemleri taklit edilir; canlı harita kaynağı veya gerçek veritabanı doğrulaması yapılmaz.

Flutter testleri, proje kökünden:

```powershell
Push-Location mobil
flutter analyze
flutter test
Pop-Location
```

Son paylaşılan tam Flutter test çalıştırmasında 45 test geçti.

Yalnız yolculuk takibi testlerini ayrıntılı çalıştırmak için:

```powershell
Push-Location mobil
flutter test test/yolculuk_takibi_test.dart --reporter expanded
Pop-Location
```

Yolculuk takibi dosyasında 11 test bulunur. Bunlar toplam 45 Flutter testinin içindedir.

Yalnız mobil durak grubu seçim testleri:

```powershell
Push-Location mobil
flutter test test/durak_grubu_secimi_test.dart --reporter expanded
Pop-Location
```

Bu dosyadaki 3 test toplam 45 Flutter testinin içindedir.

### 20 sorguluk geliştirme değerlendirmesi

Bu değerlendirme için PostgreSQL ve yerel FastAPI açık olmalıdır. API çağrıları doğal dil çözümleme servisini kullanabilir ve kota tüketebilir.

```powershell
Push-Location back
..\.venv\Scripts\python.exe -X utf8 degerlendirme_v2.py
Pop-Location
```

Araç:

- Beklentileri ve durak referansını API çağrılarından önce kaydeder.
- Plan ve referans için SHA-256 özetleri oluşturur.
- Ham yanıtları ve süreleri kaydeder.
- İstekler arasında 15 saniye bekler.
- HTTP 429, HTTP 503 veya teknik hata durumunda durur.
- Her çalıştırma için yeni klasör oluşturur; önceki sonuçları korur.
- Otomatik başarı yüzdesi hesaplamaz; davranış uygunluğu ayrıca incelenir.

Kayıtlar Windows'ta şu klasör altında tutulur:

```text
%LOCALAPPDATA%\akilli-ulasim-degerlendirme
```

### Örneklemli rota ağı kontrolü

Bu kontrol için veritabanı erişimi gerekir; FastAPI'nin açık olması gerekmez. Veritabanı salt okunur olarak incelenir.

```powershell
Push-Location back
..\.venv\Scripts\python.exe -X utf8 rota_ag_kontrol.py
Pop-Location
```

Araç bütün uygun hat kayıtlarını birlikte motora verir. Doğrudan bağlantı varlığını bağımsız sıra taramasıyla kontrol eder; dönen doğrudan ve aktarmalı seçeneklerin temel kurallarını doğrular.

Raporlar şu klasörde tutulur:

```text
%LOCALAPPDATA%\akilli-ulasim-rota-kontrol
```

### Sonuçsuz örneklerin bağımsız bağlantı kontrolü

Önce `rota_ag_kontrol.py` çalıştırılmalıdır. Ardından `rota_bulunamayan_kontrol.py` içindeki `RAPOR_ADI` değeri incelenecek raporun dosya adıyla güncellenir.

```powershell
Push-Location back
..\.venv\Scripts\python.exe -X utf8 rota_bulunamayan_kontrol.py
Pop-Location
```

Araç önceki rapordaki sonuçsuz örnekleri alır; güncel veritabanıyla motoru ve bağımsız aramayı yeniden çalıştırır. Önceki rapor ile güncel veritabanının aynı olduğu varsayılmaz.

Bağımsız arama raporu da `%LOCALAPPDATA%\akilli-ulasim-rota-kontrol` altında saklanır. Önceki rapor dosyaları yereldir; depoyu indiren başka bir kurulumda otomatik bulunmaz.

### Tarihsel HTTP adres değerlendirmeleri

Aşağıdaki HTTP adres değerlendirmeleri FastAPI açıkken başka terminalde çalıştırılır. `adres_testi_beklentiler.json` yerel değerlendirme dosyasıdır; önceki 100 sorguluk sonucu yeniden üretmek için aynı beklenti dosyası ve referanslar gerekir. Bu dosyanın depoda bulunduğu varsayılmamalıdır.

Eski değerlendirme aracının ölçütleri önceki yanıt sözleşmesine aittir. Güncel seçim gerektiren yanıtları değerlendirirken ölçütlerin uygunluğu ayrıca incelenmelidir.

#### Durak eşleştirme testi

Mevcut sabitlenmiş `adres_testi_beklentiler.json` dosyasıyla:

```powershell
Push-Location back
..\.venv\Scripts\python.exe .\adres_testi.py --aralik 15
Pop-Location
```

Tamamlanan sorgular korunur. Gemini 429 yanıtlarında betik bekleyip yeniden deneyebilir. Süre sınırları günlük kotayı artırmaz.

Beklenti dosyası testten önce hazırlanmış ve kontrol edilmiş olmalıdır. Referansları gerçek API sonuçlarına bakarak başarıyı yükseltmek amacıyla değiştirmeyin.

#### Koordinat referanslarını ilk kez hazırlama

Ham MOTAŞ JSON dosyaları `back/veriler/` klasöründeyken:

```powershell
Push-Location back
..\.venv\Scripts\python.exe .\adres_testi.py --koordinat-hazirla
Pop-Location
```

Bu adım API'ye istek göndermez.

#### Koordinat testi

```powershell
Push-Location back
..\.venv\Scripts\python.exe .\adres_testi.py --koordinat --aralik 15
Pop-Location
```

#### Düzeltilmiş referanslarla ayrı ölçüm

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

Canlı kaynak karşılaştırması veritabanına yazmaz; kaynak siteye HTTP istekleri yapar:

```powershell
Push-Location back
..\.venv\Scripts\python.exe -X utf8 motas_karsilastir.py
Pop-Location
```

Rapor ve okunan kaynaklar `back/rapor/motas_karsilastirma_*` altında tutulur. Okunamayan sayfa veya sınırlı tarama varsa karşılaştırma tamamlanmış sayılmaz. Eşleşme sonucu yalnız kontrol edilen alanlara aittir.

### Tarihsel sabit güncelleme planı

`motas_farklarini_guncelle.py`, **27 Kasım 2026 tarihli sabit plana** aittir; yeni raporlardaki bütün farkları otomatik uygulayan genel güncelleyici değildir.

Varsayılan çalıştırma salt okunur ön kontroldür. Yazma ancak `--uygula` ile yapılır; eski değerler kontrol edilir, etkilenen kayıtların yedeği alınır, işlem sonu kontrolü başarısızsa commit öncesi değişiklikler geri alınır.

Güncel veritabanına bu eski planı yeniden uygulamak rutin kurulum adımı değildir.

### Genel rapor uygulama aracı

`motas_raporunu_uygula.py`, karşılaştırma raporunu ve kaynak kapsamını kontrol ederek değişiklik planı oluşturur.

- Varsayılan çalıştırma veritabanını değiştirmez.
- Güncelleme yalnız `--uygula` seçeneğiyle yapılır.
- Mevcut veritabanı değerleri raporla karşılaştırılır; raporla uyuşmayan durumda işlem durdurulur.
- Güncelleme tek veritabanı işlemi içinde yürütülür.
- İşlem sonundaki kontrol başarısız olursa değişiklikler geri alınır.
- Güzergâh çizgileri ve sefer saatleri bu araçla güncellenmez.

Ön kontrol için proje kökünden, rapor yolunu kendi dosyanızla değiştirin:

```powershell
Push-Location back
..\.venv\Scripts\python.exe -X utf8 motas_raporunu_uygula.py --rapor "rapor\RAPOR_KLASORU\RAPOR_DOSYASI.json"
Pop-Location
```

Ön kontrol çıktısı incelendikten sonra aynı raporu uygulamak için:

```powershell
Push-Location back
..\.venv\Scripts\python.exe -X utf8 motas_raporunu_uygula.py --rapor "rapor\RAPOR_KLASORU\RAPOR_DOSYASI.json" --uygula
Pop-Location
```

Kaynakta boş veya yalnız durak kodundan oluşan adlar bulunabileceği görüldü. Bu adların veritabanındaki anlamlı durak adlarını ezmesi engellendi; eksik adlar ayrıca uyarı olarak raporlandı.

Yeni bir durak kaynakta eksik adla bulunuyorsa hat–durak bağlantısının korunması için eklenebilir; eksik ad uyarısı, kaydın adının tamamlandığı anlamına gelmez.

Altı durağın koddan oluşan adları, geçmiş kaynaklardaki son bilinen adlarla ayrıca tamamlandı. Önceki ve yeni adlar ile kaynak bilgileri `durak_ad_gecmisi` tablosunda saklandı. Bu işlemde koordinatlar ve hat–durak sıraları değiştirilmedi.

Veritabanındaki veri düzeltmeleri GitHub'a kod gönderilmesiyle başka kurulumlara otomatik aktarılmaz.

`sefer_kontrol.py` yalnız `back/veriler/` içindeki 100 ve 253 hatlarının yerel çizelge sayılarını inceler; canlı sefer doğrulaması yapmaz.

## Bilinen Sınırlamalar

- Toplu taşıma verileri kaynak siteden indirilen kayıtları temsil eder; canlı araç veya sefer verisi değildir.
- Kaynakla aynı olmak, kaynak kaydının eksiksiz veya sahada doğru olduğunu tek başına kanıtlamaz.
- Geçmiş kaynaklardan tamamlanan durak adlarının güncel sahada doğrulanması ayrıca gerekir.
- Haversine mesafesi kuş uçuşudur; yürüyüş yolu, yol geçişi veya erişilebilirlik kontrolü yapılmaz.
- Durak adıyla yapı veya işletme adı aynı olsa bile koordinatları aynı kabul edilmez.
- Aynı adlı durakların birlikte değerlendirilmesi, duraklar arasında yürünebilir bağlantı bulunduğunu veya iki durağın aynı fiziksel noktada olduğunu doğrulamaz.
- Otomatik konum türü belirleme kuralları her belirsiz ifadeyi çözemez; gerektiğinde `durak` veya `adres` tercihi verilmelidir.
- Yazım önerileri bütün hatalı ifadeleri çözemez; belirsiz adaylar kullanıcı onayı gerektirir.
- LLM isteminde özgün yazımın korunması istenir; bu talimat modelin bütün sorgularda kurala uyacağını garanti etmez.
- Yakın durak adayları yarıçap ve aday sayısıyla sınırlıdır.
- Rota araması doğrudan ve tek aktarmalı seçeneklerle sınırlıdır; birden fazla aktarma ve bütün ağ için en hızlı rota hesabı yapılmaz.
- Konum takibi yalnız ilgili harita ekranı ön plandayken çalışır; arka plan veya kilitli ekran bildirimi yoktur.
- Cihazın bildirdiği doğruluk ve kuş uçuşu yakınlığı, doğru durakta veya yolun doğru tarafında olduğunuzu garanti etmez.
- Haritada güzergâh bölümü kesme yaklaşık durak–çizgi eşleştirmesine dayanır; kaynak geometrisindeki boşluklar ve belirsizlikler korunur.
- Haritada yolculuk bölümünün gösterilmiş olması, çizginin gerçek güzergâhla sahada doğrulandığı anlamına gelmez.
- Gerçek yolculukta otomatik yaklaşma uyarısı henüz saha testinden geçmemiştir.
- Kontrollü konum akışı testleri gerçek cihazın hareket hâlindeki GPS davranışını ve uyarı zamanlamasını bütünüyle temsil etmez.
- Sefer saatleri hattın başlangıç durağındaki kalkış saatleridir; ara duraktan geçiş saati değildir.
- Aktarmalarda araçların saat açısından birbirine yetişmesi hesaplanmaz.
- Dönüş listesi olmayan hatlar için gidiş sırası ters çevrilerek dönüş üretilmez.
- Nominatim her özel işletme, yapı veya yazım biçimi için sonuç döndürmeyebilir.
- Harita kaynağından bir yerin kaydedilmesi, koordinatının bağımsız olarak doğrulandığı anlamına gelmez.
- Gemini kota veya servis hataları adres çözümleme akışını kesintiye uğratabilir.
- USB port yönlendirmesi ve geçici HTTPS tüneliyle yapılan telefon denemeleri bilgisayardaki API'ye bağlıdır.
- Kalıcı backend ve veritabanı dağıtımı henüz yapılmamıştır.
- Geliştirme sırasında kullanılan sorgu setlerindeki sonuçlar bağımsız genel başarı ölçümü değildir.
- Örneklemli rota kontrolleri bütün durak çiftlerinin doğrulandığı anlamına gelmez.
- Mevcut test sonuçları tüm adreslerde, hatlarda ve yük koşullarında aynı başarıyı garanti etmez.

## Planlanan Çalışmalar

- Gerçek yolculukta otomatik yaklaşma ve iki etaplı aktarma uyarılarının saha testi
- Farklı Android cihazlar, konum izinleri ve zayıf ölçüm koşullarının değerlendirilmesi
- Geliştirmede kullanılmamış adres ve rota örnekleriyle bağımsız değerlendirme
- Doğal dil uçlarının yanıt süresinin iyileştirilmesi
- Eşzamanlı yük ve kaynak tüketimi ölçümleri
- Üretim API adresi, HTTPS ve bağımsız mobil dağıtımın hazırlanması
- Gereksinime göre arka plan takibi ve sistem bildirimlerinin ayrıca tasarlanması

Kalıcı sunucu kurulumu, geliştirme ve doğrulama çalışmalarından sonraki aşamaya bırakılmıştır.

## Veri Kaynakları ve Atıf

- [MOTAŞ Hatlar](https://motas.com.tr/ulasim/hatlar)
- Adres araması: OpenStreetMap Nominatim
- Harita verisi: © OpenStreetMap contributors
- [OpenStreetMap telif ve lisans bilgileri](https://www.openstreetmap.org/copyright)

Nominatim kullanımı sırasında istekler sınırlandırılır ve sonuçlar önbelleğe alınır. Harita araması kullanıcı isteğiyle başlatılır; yazılan her karakter için dış servise otomatik tamamlama isteği gönderilmez.

## Geliştiren

Asel Ünlü — İnönü Üniversitesi, Bilgisayar Mühendisliği