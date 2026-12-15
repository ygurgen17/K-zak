# Kızak – Mountain Survival

Karlı bir dağın zirvesinden snowboard ile inerken hayatta kalmaya çalıştığın 3D mobil oyun.

**İndir:** [Releases](../../releases/latest) → `Kizak.apk`

## Kontroller

| Dokunmatik | Klavye | İşlev |
|---|---|---|
| Sol yarıda sağa/sola sürükle | A / D, ← / → | Dönüş (havada: kendi ekseninde dönme) |
| GAZ | W / ↑ / Shift | Hızlanma (enerji harcar) |
| FREN | S / ↓ | Yavaşlama |
| ZIPLA | Boşluk | Zıplama (dururken: itme) |
| VUR | F / E | Silahla vur |
| Sol çubuk (inmişken) | W A S D | Yürü |
| İN / BİN | – | Durunca tahtadan in, mola ver |
| Besin / Can / Çakmak | – | Envanterden ye, iyileş, ateş yak |
| II / Geri tuşu | Esc | Duraklat |

## Bölümler

1. **Zirve**: gündüz, seyrek orman
2. **Karanlık Orman**: gün batımı, sık orman, daha çok kurt ve ayı, daha soğuk
3. **Yeti Kaçışı**: gece; arkadan Yeti kovalar, önde ağaç arkasında pusu kurtları

Bir bölümü bitirince sonraki açılır. Her bölümde 3 **dağ kulübesi** var: kontrol noktası (bayılınca oradan devam), mini market, güvenli dinlenme ve ısınma.

## Hayatta kalma

- **Can, Enerji, Sıcaklık.** Kayarken üşürsün (hız = rüzgâr); kalın mont üşümeyi azaltır. Sıcaklık 30'un altında titreme başlar, dönüş zorlaşır; 0'da can gider.
- **Isınma ve dinlenme:**

| Yer | Enerji | Can | Isınma |
|---|---|---|---|
| Açıkta durmak | +1/sn | – | yavaş üşür |
| Kar çukuru | +3/sn | +0,8/sn | +0,8/sn |
| Çukurda ateş | +7/sn | +3/sn | +4/sn |
| Kulübe | +8/sn | +4/sn | +6/sn |

- Dur → **İN** → yürü → **KAZ** → **ATEŞ YAK** (çakmak + odun). **ODUN KES** için balta gerekir. Tahtaya geri yürüyüp **BİN**.
- **Et** yalnızca ateşte ya da kulübede pişirilip yenir (+50 enerji, +20 can).

## Hayvanlar ve dövüş

- **VUR** ile silahla vur. Sopa (hasar 1), Buz baltası (2), Mızrak (3, uzun menzil).
- **Kurt** (2 can): hızla çarparsan devrilir. Senden hızlı kayamaz; yavaşlarsan ısırır.
- **Ayı** (6 can): çarparsan sen düşersin.
- **Geyik / karaca**: saldırmaz, sesten kaçar (hız, gaz, sert iniş). Çarparsan ikiniz de devrilirsiniz.
- **Yeti**: silah işlemez, sadece kaçılır. Kulübede ve ateş başında güvendesin.
- Hayvanlar ateşten ve kulübeden korkar. Devrilen hayvandan altın ve et düşer.

## Altın ve market

- Yolda altın sıraları, bölüm sonu ödülü (100 / 200 / 300) ve **zıplama ödülü**:
  - 20 km/sa üstünde kalkış. 1 m: 3 · 2 m: 10 · 3 m: 20 · 5 m: 40 · 7 m: 80 · 9 m: 150 altın.
  - Havada çubuk: sağa-sola = dönüş (180° ×1,5, 360° ×2, 720° ×4), yukarı = öne takla, aşağı = geriye takla (her takla ×3). Yarım takla ile inersen düşersin.
  - Düşmeden seri: ×1,5 / ×2 / ×3.
  - Her üçüncü rampa büyük (arkasında çukur): yüksek uçuş için.
- **Market** (menü, duraklat, kulübe, bölüm sonu):
  - Çanta: Besin 30 · Çakmak 40 · Odun 20 · İlk yardım 60
  - Sürüş: Ahşap / Karbon (800) / Pro (2000) snowboard; Tahta (600) / Metal (1200) / Yarış (2500) kızak
  - Mont: İnce / Kışlık (500) / Kutup (1500)
  - Silah: Sopa / Buz baltası (700) / Mızrak (1600)
  - Alet: Balta (300), Kürek (başlangıç)
  - Geliştirme: Enerji, Güç, Balta, Kürek
- Her şey cihaza kaydedilir. Ayarlardan ses ve ipuçları açılıp kapanır.

## Durum: Aşama 1 – Oynanabilir prototip

- Kodla üretilen 2,4 km'lik dağ: kıvrılan vadi, dik ve yumuşak bölümler, tümsekler
- Snowboard fiziği: eğim ivmesi, kenar tutuşu (carving), sürtünme, hava direnci, fren
- Rampalar ve gerçek havalanma; havada dönüş (180°, 360°…) ve iniş kontrolü
- Kötü iniş ve engele çarpma → düşme ve hasar; can biterse bayılma
- Ağaçlar ve kayalar (alçak kayaların üstünden atlanabilir)
- Takip kamerası, kar püskürtme efekti, sis ve gölgeler
- Arayüz: can, hız, rakım, kalan mesafe, süre, duraklatma, oyun sonu

## Teknik

- **Motor:** Godot 4.8, GDScript, Mobile renderer (desteklenmezse OpenGL'e düşer)
- **Derleme:** `main`'e her yüklemede GitHub Actions testleri çalıştırır, APK'yı derler ve Releases'a ekler.

### Mimari

```
autoload/   EventBus (sistemler arası sinyaller), InputSetup (giriş eylemleri)
world/      TerrainGen (yükseklik fonksiyonu), World (mesh, ağaç, kaya, işaretler)
player/     BoardPhysics (saf fizik), Player, HealthComponent, FollowCamera
ui/         Hud, TouchControls
systems/    Inventory, EnergyComponent, Campfire, SnowPit, Shop
autoload/   ... Profile (kayıt), Sfx (ses), GameSession (bölümler)
audio/      Kodla sentezlenmiş sesler (tools/gen_sounds.py)
tests/      run_tests.gd (birim), scenario.gd (senaryo), autoplay.gd (otomatik oynanış)
signing/    APK imza anahtarı
```

- Görsel zemin ve fizik aynı yükseklik fonksiyonunu kullanır: gördüğün zemin, üzerinde kaydığın zemindir.
- `BoardPhysics` sahneden bağımsızdır; testlerde tek başına çalışır.
- Sistemler birbirini doğrudan çağırmaz, `EventBus` sinyalleriyle haberleşir.

### Yerelde test

```bash
godot --headless --path . --import
godot --headless --path . -s res://tests/run_tests.gd
godot --headless --path . --fixed-fps 60 -- --autoplay --seconds=120
```

## Yol haritası

1. ✅ Prototip: kayma fiziği, kamera, dağ, engeller, rampalar
2. Kayak modu, buz / derin kar zeminleri, bölgeler (orman, kayalık, buzlu geçit)
3. Eşya toplama ve envanter (ağırlık, kapasite)
4. Hayatta kalma statları: açlık, susuzluk, enerji, vücut sıcaklığı
5. Kamp: ateş, yemek, kar eritme, uyku
6. Gündüz/gece, kar fırtınası, sis, rüzgâr, çığ
7. Yaralanma, ekipman aşınması, gelişim sistemi
8. Optimizasyon ve cila

> Not: `signing/kizak.keystore` yalnızca yandan yükleme (sideload) için kullanılan bir anahtardır. Play Store'a çıkmadan önce gizli bir anahtar oluşturulup GitHub Secrets'a taşınmalıdır.
