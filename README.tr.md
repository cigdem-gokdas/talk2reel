<picture>
    <source media="(max-width: 600px) and (prefers-color-scheme: dark)" srcset="art/tr/hero-mobile-dark.svg">
    <source media="(max-width: 600px)" srcset="art/tr/hero-mobile-light.svg">
    <source media="(prefers-color-scheme: dark)" srcset="art/tr/hero-dark.svg">
    <img src="art/tr/hero-light.svg" width="860" alt="talk2reel. Kliplerini ver, sevdiğin gibi kurgulanmış videonu al. Kurgu Mac&#x27;inde, yalnız Apple&#x27;ın kendi çatılarıyla yapılır. Ses çubuklarının arasındaki boşluklar kapanıyor, yanda bir telefonda altyazıyla konuşan biri var.">
</picture>

# talk2reel

[English](README.md)

Video çeken ama kurguyu sevmeyenler için. Claude'a tek bir kayıt ya da klip ve fotoğraf dolu bir klasör verirsin, istersen bir cümleyle ne istediğini söylersin: konuşma, vlog, dans, gezi, tarif, maç, ders.

- **Konuşma:** sessizlikleri, "ııı"ları ve iki kez başladığın cümleleri çıkarır. Sessiz bir anı kesmeden önce görüntüye bakar; kaldırıp gösterdiğin fincan videoda kalır.
- **Çok klip:** hepsine bakar, anları seçip sıraya koyar, istersen şarkının vuruşuna göre keser. Aynı dansın farklı kayıtları şarkıdaki yerini kendi bulur.
- **Sana yakışan, ya da hiçbiri:** altyazı, geçiş, ağır çekim, adı geçen şeyin görseli, kodla çizilmiş grafik, telifsiz müzik.
- **Dikey ya da yatay:** Reels, Shorts ve TikTok, YouTube ya da tek kayıttan ikisi birden.

Neyi sevdiğini hatırlar; sonraki videoda daha az anlatırsın.

Kurulum sorusu yok. Söylediklerinden, daha önce kurguladığın bir videodan ve değiştirdiklerinden öğrenir.

Baktığım öbür video skill'leri ffmpeg, Whisper, Python, Node ya da ücretli anahtar istiyor. Bu, macOS'te zaten bulunan çatıların üstünde yaklaşık 3.900 satır Swift. Videon Mac'inden çıkmaz.

**Deneysel.** Test videolarında ve üç konferans konuşmasında ölçüldü. Dans ve çok kamera yalnız test için üretilen kayıtlarla denendi, iPhone kaydıyla henüz denenmedi.

<img src="docs/talk.webp" width="860" alt="Solda kürsüde konuşan birinin geniş çekimi. Sağda ondan çıkan dört dikey kare: adı altyazıda, Üsküdar derken üstte Boğaz, mavi çizginin yanında büyük harflerle görevi ve yüzüne yakınlaşma">

Solda kayıt, sağda tek bir sonuçtan dört an: altyazı, yerin adı geçerken internetten bulunan fotoğraf, Claude'un bu cümle için yazdığı grafikte görevi ve yakınlaşma. Mavi, yanındaki amblemin mavisi. 50 saniye 22'ye indi.

## Çalıştır

| Gereken | |
|---|---|
| macOS 26 ya da üstü | kullanılan konuşma tanıma bu sürümle geldi. macOS 27.2, M3, 8 GB'ta denendi |
| Apple işlemcili Mac | hazır indirme için. Intel Mac'te derlemek gerekir, orada denenmedi |
| Claude Code | yalnız skill için. Komutlar onsuz da çalışır |

```bash
mkdir -p ~/.claude/skills
curl -L https://github.com/cigdem-gokdas/talk2reel/releases/latest/download/talk2reel-skill.tar.gz | tar -xz -C ~/.claude/skills
```

Bu, [Releases](https://github.com/cigdem-gokdas/talk2reel/releases/latest) sayfasındaki hazır skill, 1 MB'tan küçük. Kendin derlemek istersen Apple'ın komut satırı araçlarını kur (`xcode-select --install`, ücretsiz, birkaç GB) ve depoyu aynı klasöre klonla. Birden çok klip, fotoğraf, müziğe göre kesim ve `change`, `text`, `note`, `account` komutları v0.2.0'dan sonra geldi: sonraki sürüme kadar yalnız klonda var.

Ya da eklenti olarak. Claude Code'da:

```
/plugin install talk2reel --marketplace cigdem-gokdas/talk2reel
```

Eklenti hazır aracı değil kodu getirir; bu yüzden aynı komut satırı araçlarını ister ve ilk çalıştırmada kendini derler. İki yoldan birini seç, ikisini birden kurma.

Sonra kaydının olduğu klasörde Claude Code'u aç ve yaz:

> me.mov videomu kurgula, reels yap. Altyazı istemiyorum, geçişler hızlı, müzik sakin olsun.

YouTube için, içindeki Reels'lerle birlikte:

> konusma.mov'u YouTube için kurgula, bölümleri de yaz. Sonra içinden iki reels çıkar.

Bütün bir klasör:

> Kaş klasöründeki kliplerden dikey bir vlog yap, song.m4a'nın ritmine göre kes. Tekneden düştüğüm yer kalsın.

Sevdiğin bir videon varsa önce onu göster; ölçer ve bakar:

> Ben böyle kurguluyorum: eski.mp4. me.mov'u da böyle yap.

Klonlanan kopya ilk çalıştırmada aracı derler, yaklaşık 20 saniye. Bir dili ilk kez kullanınca macOS o dilin modelini Apple'dan indirebilir.

Claude olmadan:

```bash
cd ~/.claude/skills/talk2reel
bin/talk2reel transcribe ~/Movies/me.mov --language tr-TR    # me.edit.json yazar, dökümü gösterir
bin/talk2reel render ~/Movies/me.edit.json                   # me.reel.mp4 yazar
bin/talk2reel check ~/Movies/me.edit.json ~/Movies/me.reel.mp4
```

Kesimler, görseller, geçişler ve müzik tek dosyada, `me.edit.json` içinde. Elle ya da kısa satırlarla değiştirip yeniden işleyebilirsin:

```bash
bin/talk2reel show me.edit.json                       # numaralı cümleler
bin/talk2reel change me.edit.json cut 12-15 repeated  # uncut, keep, fix, set, add, replace, remove da var
bin/talk2reel text me.edit.json                       # yalnız kalan söz, okumak için
bin/talk2reel note me.edit.json "köpek kalsın"        # me.notes.md'de durur, sonraki sohbet oradan sürer
```

Claude da böyle çalışır; her kelimenin saniyesini tutan dosyayı okuması gerekmez: 3 dakikalık konuşmada o dosya 46.000, numaralı cümleler 4.200 karakter. Bütün cümleleri ve en geç iki saniyede bir kareyi görür; o bakmadan hiçbir şey elenmez.

Kaydın yalnız okunur: sonucu onun ya da senin seçtiğin adda duran bir dosyanın üstüne yazmaz. Alanlar ve ayarlar [İngilizce README](README.md#say-what-stays)'de.

## Dikey, yatay ya da ikisi

<img src="docs/both.webp" width="860" alt="Aynı an iki kez. Solda YouTube için yatay: konuşmacı, yanındaki boş duvarda büyük harflerle görevi, altta tek satır altyazı. Sağda Reels için dikey: görüntü ona göre kesilmiş, aynı yazı ceketinin üstünde, altyazı iki satır">

Tek kurgu, iki biçim: Reels, yatay videonun içinden `version` ile alındı. Yazı ve grafik yeni yerini kendi buldu.

| İstediğin | |
|---|---|
| Reels, 9:16 | `transcribe me.mov --shape vertical`. Görüntü yüzünü izler |
| YouTube videosu, 16:9 | `transcribe me.mov --shape wide`. Altta tek sakin altyazı satırı ya da hiç; kartlar yanında durur; `chapters` bölümleri açıklamaya yapıştırman için süreleriyle yazılır. Sonuç `me.youtube.mp4` |
| uzun videodan Reels | `version me.edit.json --from 412 --to 530`. 412 ile 530 arasındaki kelimeler dikey `me.1.edit.json` olur; kesimlerin ve düzeltmelerin korunur |
| tamamının öbür biçimi | `version me.edit.json --shape vertical` |

`--shape` yazmazsan hep kullandığın biçimi seçer. Seni henüz tanımıyorsa dikey olmayan ve 3 dakikadan uzun kayıt yatay kalır, gerisi Reels olur. Tarzın her biçim için ayrı tutulur: YouTube'da altyazı istememen Reels'te de istemediğin anlamına gelmez.

## Çok klip, müzik, konuşmasız görüntü

```bash
bin/talk2reel gather ~/Movies/dans --music ~/Movies/song.m4a --no-words    # dans.edit.json yazar
bin/talk2reel look ~/Movies/dans/dans.edit.json                            # her klipten kareler
```

`gather` saniye saniye ne kadar hareket ve ses olduğunu söyler, konuşulanı yazıya döker, şarkının hızını ve açıldığı yeri bulur. Claude karelere bakar ve parçaları (`takes`) sırayla yazar:

| Bir parça | |
|---|---|
| `{"clip": 2, "from": 14.2, "beats": 4}` | dört vuruş sürer, kesim vuruşa denk gelir. `seconds` ya da `to` da olur |
| `{"clip": 1, "beats": 8}` | `from` yok: o anda duyulan müziğe ait adımları gösterir |
| `{"clip": 3, "talk": true}` | biri konuşuyor: sessizlikler çıkar, altyazı gelir, müzik kısılır |
| `"speed": 0.5` | ağır çekim; 2 iki kat hızlı |
| `"push": 1.08`, `"focus": [0.7, 0.4]` | yavaşça yakınlaşır; kadrajda kalacak nokta |
| `"volume": 0`, `"enter": "whip"` | kendi sesi kapalı; geçişle başlar |

`render … --no-music` aynı kesimleri şarkısız verir; şarkıyı Instagram ya da TikTok'un içinden eklersin. Claude'un dans, vlog, gezi, yemek, ürün, spor, etkinlik, ekran kaydı ve fotoğraf için okuduğu rehber: [FOOTAGE.md](FOOTAGE.md).

## Görsel, grafik, müzik

```bash
bin/talk2reel find picture Galata Tower            # serbestçe kullanılabilenler, önizleme sayfasıyla
bin/talk2reel find music calm piano
bin/talk2reel get 3 ~/Movies/me.edit.json          # me.assets klasörüne, yapanın adıyla
bin/talk2reel graphics                             # title, number, list, compare, quote, bars
```

Aramalar Wikimedia Commons ve Openverse'e gider; yalnız kamu malı, CC0 ve CC BY olanlar gösterilir. Paylaşırken kimin adını yazman gerektiğini `render` söyler. Kendi fotoğrafın ve klibin de aynı şekilde eklenir.

Grafikler koddur, görsel üreten bir yapay zekâ yok: Claude senin cümlen için `draw(t, d)` işlevi olan bir .html sayfası yazar, araç onu internetsiz, kare kare çizer. Hazır gelen altı grafik düz bir sayı ya da liste içindir.

Şablona değil sana benzesin diye renkler kendi kaydındaki küçük ve canlı bir şeyden gelir, yazı kutusuz, görüntünün üstünde durur, tuttuğun grafik de senin olarak `~/.talk2reel/graphics` klasörüne kaydedilip yeniden kullanılır.

## Senin tarzın

| Sen | O ne öğrenir |
|---|---|
| söylersin: "altyazı istemem" | hemen. `bin/talk2reel say "altyazı istemem" captions=false` |
| bitmiş bir videonu gösterirsin | hemen: biçim, tempo, müziğin vuruşuna göre kesilip kesilmediği, altyazı ve yeri, sessizlikler, ses düzeyi. `bin/talk2reel study eski.mp4` |
| sonucu düzeltirsin | ikinci seferde: altyazının görünüşü, duraklar, adların yazılışı, geri koyduğun kesimler; hangi geçişi, grafiği, sesi tuttuğun, sildiğin ya da istediğin; parçaların ne kadar sürdüğü, hangi görüntüyü çıkardığın. `bin/talk2reel learn ~/Movies/me.edit.json` |

Söylediğin gösterdiğinden, sonradan iki kez düzelttiğin ikisinden de güçlüdür. `bin/talk2reel style` hepsini gösterir, `forget` birini ya da tümünü siler. Mac'indeki `~/.talk2reel/style.json` dosyasında durur. `bin/talk2reel skill` bunu sana ait bir Claude skill'i olarak yazar: `my-video-style`.

### Aynı tarz bütün Mac'lerinde

Tarzın sen istemedikçe tek Mac'te kalır. Her yerde olsun istersen:

> Video tarzımı Claude hesabıma kaydet.

Claude `style.json` dosyasını ve kendi grafiklerini küçük, özel bir eklenti olarak paketler ve onayınla Claude hesabına kaydeder. Claude Code onu aynı hesapla giriş yaptığın her Mac'e getirir, orada değiştirdiğinin üstüne yazmaz. Herkese açık değildir, hiçbir depoda durmaz. Kestiğin ya da geri koyduğun bazı cümleler içindedir. Tarzın büyüyünce Claude yeniden kaydetmek isteyip istemediğini sorar. Senin olmayan bir Mac'ten ayrılırken `~/.talk2reel` klasörünü sil.

Sayar ve cümlelerini saklar; arkasında eğitilmiş bir model yok. Uzun bir kayıtta Claude önce tek başına anlaşılan iki üç anı önerir, sen seçersin.

## Nasıl çalışır

<picture>
    <source media="(max-width: 600px) and (prefers-color-scheme: dark)" srcset="art/tr/flow-mobile-dark.svg">
    <source media="(max-width: 600px)" srcset="art/tr/flow-mobile-light.svg">
    <source media="(prefers-color-scheme: dark)" srcset="art/tr/flow-dark.svg">
    <img src="art/tr/flow-light.svg" width="860" alt="Kayıttan videoya: sözler, vuruşlar ve yüzler bulunur, Claude kesimleri ve eklenecekleri senin tarzınla seçer, kesimler tam kareye denk gelir, görseller, grafikler ve altyazı çizilir, video çıkar, onun hakkında söylediklerin sonraki video için style.json dosyasında kalır">
</picture>

## Ölçümler

30 Aralık 2026, M3 işlemcili 8 GB MacBook.

| Soru | Sonuç |
|---|---|
| Görüntü ile ses kayıyor mu? | 5 test videosunda en çok 1 ms: yatay, dikey, döndürülmüş, HDR, değişken kare hızı |
| Cümle yarım kalıyor mu? | bu videolarda 20 cümlenin 0'ı |
| Türkçe kelime ne kadar yanlış? | insanların okuduğu 2.166 kelimede %10,9 ([FLEURS](https://huggingface.co/datasets/google/fleurs)), harfte %3,3 |
| Kesim gerçek konuşmayı bozuyor mu? | üç konuşmanın 10 dakikasında, yeniden dinleyince kesim yanındaki kelimelerin %8,9'u, diğerlerinin %5,5'i farklı çıktı. Yani biraz: kesim yerlerini dinle |
| Ne kadar sürüyor? | 3 dakikalık konuşma: döküm 12, işleme 38 saniye. Bir fotoğraf, iki grafik ve müzikli 22 saniyelik video: 12 saniye |
| Uzun kayıtta? | 1 Ocak 2027: bir konuşmanın yedi kez art arda eklenmesiyle yapılan 23 dakika 71 saniyede yazıya döküldü, 4,5 dakikada 234 kesimli 19 dakikalık YouTube videosu oldu, 1,3 GB bellekle. Full HD'de sonucun uzunluğunun yaklaşık üçte biri sürer. 4K denenmedi |
| Ses sonuna kadar görüntüyle mi? | 13,5 dakikaya yayılan 200 işaret, geldikleri kayda göre en çok yaklaşık 1 ms oynadı |
| Eski videoyu doğru okuyor mu? | kendi sonuçlarından birinde altyazının yeri 0,70 (doğrusu 0,70), 4 kelime (4), boyut 81 (82). Gürültülü yerde sessizlikleri uzun ölçüyor, kısık müzikten yalnız şüpheleniyor |
| Dans şarkısıyla aynı anda mı? | 2 Ocak 2027, bir şarkının üretilmiş üç kaydı, dikey, yatay ve HDR: şarkıdaki yeri 2 ms içinde bulundu, kesimler bir kare içinde vuruşta, hareketle vuruş arası en çok 31 ms |
| Vuruşlar düzenli mi? | 2 Ocak 2027, altı gerçek müzik parçasında adımların en çok %4'ü düzensiz |

## Sınırlar

- On Türkçe kelimeden biri düzeltme ister, çoğu ad ve ek.
- Konuşanları birbirinden ayırmaz. Bir videonun kayıtları toplam 30 dakikayı geçmesin.
- Hareketi ölçer, anlamı değil: hangi anın iyi olduğuna Claude durağan karelere bakarak karar verir. Hızlı dansta ve sporda kesimlere kendin de bak.
- Claude sözlerine ve durağan karelere bakarak karar verir. Seçtiği müziği duyamaz, yalnız etiketlerini okur: paylaşmadan önce dinle.
- Ücretsiz aramaların sınırı var: Openverse anahtarsız günde on arama verir, Commons bazen meşguldür.
- **Mac'inden ne çıkar:** Claude ile kullanırsan söylediklerinin metni ve videodan küçük durağan kareler Claude'a gider, çünkü onlara bakarak seçer. Videonun kendisi ve ses gitmez. Arama yaparsan aradığın kelimeler Wikimedia ve Openverse'e gider.

Çiğdem Gökdaş, Claude Code ile yaptı. Bozulan bir şey olursa `check` çıktısıyla [issue aç](https://github.com/cigdem-gokdas/talk2reel/issues).

[Apache 2.0](LICENSE): kullanabilir, değiştirebilir, onunla yaptığını satabilirsin. Kodu bir fork'ta ya da kendi ürününün içinde dağıtırsan adımın ve bu adresin yazdığı [NOTICE](NOTICE) dosyası onunla kalmalı. Kurguladığın videolarda ad geçmesi gerekmez.

Görseldeki konuşma: [Wikidata Istanbul 2022, Hakan Özdemir](https://commons.wikimedia.org/wiki/File:Wikidata_Istanbul_2022_-_A%C3%A7%C4%B1l%C4%B1%C5%9F_B%C3%B6l%C3%BCm%C3%BC,_Hakan_%C3%96zdemir_(1._G%C3%BCn,_T%C3%BCrk%C3%A7e).webm), Wikimedians of Turkic Languages User Group, CC BY 3.0; burada kurgulandı. İçindeki fotoğraf: [View of the Maiden Tower](https://www.flickr.com/photos/45188029@N07/5197972911), The Puzzler, CC BY 2.0.
