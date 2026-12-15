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
| İN / BİN | – | Durunca tahtadan in, mola ver |
| Besin / Can / Çakmak | – | Envanterden ye, iyileş, ateş yak |
| II / Geri tuşu | Esc | Duraklat |

## Bölümler

1. **Zirve** – gündüz, seyrek orman
2. **Karanlık Orman** – gün batımı, sık orman, daha fazla kurt ve ayı

Can, enerji ve çanta bir sonraki bölüme taşınır. Duraklat menüsünden istediğin bölüme geçebilirsin.

## Hayatta kalma

- **Enerji** kaydıkça, gaz verdikçe ve zıpladıkça azalır. Biterse yavaşlarsın ve canın erir.
- Yolda ışık sütunlu eşyalar: **Besin** (+35 enerji, +10 can), **İlk yardım** (+40 can), **Çakmak**.
- Dur → **İN** → ağaç dibindeysen **Çakmak** ile ateş yak. Ateş başında can ve enerji hızla dolar (60 sn).
- **Kurtlar** (sürü hâlinde) ve **ayılar** yaklaşınca kovalar. Onlardan hızlı kayarsan ısıramazlar; yavaşlar, düşer ya da durursan saldırırlar. Ateşten korkarlar.
- Normal zıplamalar can götürmez; yalnızca çok sert inişler ve hızlı çarpmalar zarar verir.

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
tests/      run_tests.gd (birim testleri), autoplay.gd (otomatik oynanış)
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
