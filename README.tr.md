<picture>
    <source media="(max-width: 600px) and (prefers-color-scheme: dark)" srcset="art/tr/hero-mobile-dark.svg">
    <source media="(max-width: 600px)" srcset="art/tr/hero-mobile-light.svg">
    <source media="(prefers-color-scheme: dark)" srcset="art/tr/hero-dark.svg">
    <img src="art/tr/hero-light.svg" width="860" alt="talk2reel. Konuştuğun kaydı ver, altyazılı dikey videonu al. Kurgu Mac&#x27;inde, yalnız Apple&#x27;ın kendi çatılarıyla yapılır. Ses çubuklarının arasındaki boşluklar kapanıyor, yanda bir telefonda altyazıyla konuşan biri var.">
</picture>

# talk2reel

[English](README.md)

Kendini konuşurken çeken ama kurguyu sevmeyenler için. Kaydı Claude'a verirsin. Ne dediğini okur, sessizlikleri, "ııı"ları ve iki kez başladığın cümleleri çıkarır; yüzünü takip eden, altyazısı kelime kelime yanan dikey bir video verir.

Baktığım öbür video skill'leri ffmpeg, Whisper, Python, Node ya da ücretli anahtar istiyor. Bu, macOS'te zaten bulunan çatıların üstünde yaklaşık 1.100 satır Swift. Videon Mac'inden çıkmaz.

**Deneysel.** Test videolarında ve üç konferans konuşmasında ölçüldü. iPhone kaydıyla henüz denenmedi.

<img src="docs/talk.webp" width="860" alt="Solda kürsüde konuşan birinin geniş çekimi. Sağda ondan çıkan iki dikey kare: yüzü ortada, altyazıda söylenen kelime sarı">

Solda kayıt, sağda sonuçtan iki an. Konuşma 33 kesimle 198 saniyeden 165 saniyeye indi.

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

Bu, [Releases](https://github.com/cigdem-gokdas/talk2reel/releases/latest) sayfasındaki hazır skill, 1 MB'tan küçük. Kendin derlemek istersen Apple'ın komut satırı araçlarını kur (`xcode-select --install`, ücretsiz, birkaç GB) ve depoyu aynı klasöre klonla.

Sonra kaydının olduğu klasörde Claude Code'u aç ve yaz:

> me.mov videomu kurgula, reels yap. Türkçe konuşuyorum.

Klonlanan kopya ilk çalıştırmada aracı derler, yaklaşık 20 saniye. Bir dili ilk kez kullanınca macOS o dilin modelini Apple'dan indirebilir.

Claude olmadan:

```bash
cd ~/.claude/skills/talk2reel
bin/talk2reel transcribe ~/Movies/me.mov --language tr-TR    # me.edit.json yazar, dökümü gösterir
bin/talk2reel render ~/Movies/me.edit.json                   # me.reel.mp4 yazar
bin/talk2reel check ~/Movies/me.edit.json ~/Movies/me.reel.mp4
```

Kesimlerin hepsi tek dosyada, `me.edit.json` içinde. Elle değiştirip yeniden işleyebilirsin; kaydın yalnız okunur: sonucu onun ya da senin seçtiğin adda duran bir dosyanın üstüne yazmaz. Alanlar ve ayarlar [İngilizce README](README.md#say-what-stays)'de.

## Senin tarzın

İlk sonucu istediğin gibi düzelt: bir cümleyi geri koy, altyazıyı kısalt, bir adı doğru yazdır. Video içine sinince söyle ya da şunu çalıştır:

```bash
bin/talk2reel learn ~/Movies/me.edit.json
```

İlk sonuçla seninkini karşılaştırıp farkı Mac'indeki `~/.talk2reel/style.json` dosyasına yazar. İki videoda yaptığın şey alışkanlık sayılır ve sonraki video onunla başlar: altyazının görünüşü, duraklamaların uzunluğu, adların yazılışı. Sürekli geri koyduğun kesimleri de adıyla söyler, Claude onları önermeyi bırakır. `bin/talk2reel style` hepsini gösterir; dosyayı silersen unutur.

Tahmin etmez, sayar: arkasında eğitilmiş bir model yok, iki düzeltilmiş videodan önce hiçbir şey bilmez.

Uzun bir kayıtta Claude önce tek başına anlaşılan iki üç anı süreleriyle önerir, sen seçersin.

## Nasıl çalışır

<picture>
    <source media="(max-width: 600px) and (prefers-color-scheme: dark)" srcset="art/tr/flow-mobile-dark.svg">
    <source media="(max-width: 600px)" srcset="art/tr/flow-mobile-light.svg">
    <source media="(prefers-color-scheme: dark)" srcset="art/tr/flow-dark.svg">
    <img src="art/tr/flow-light.svg" width="860" alt="Kayıttan videoya: Apple Speech kelimeleri duyar, kesilecek yerleri Claude ya da sen tek bir JSON dosyasında seçersin, kesimler tam kareye denk gelir, Vision yüzü bulur, Core Image altyazıyı çizer, 9:16 video çıkar ve check onu yeniden dinler">
</picture>

## Ölçümler

30 Aralık 2026, M3 işlemcili 8 GB MacBook.

| Soru | Sonuç |
|---|---|
| Görüntü ile ses kayıyor mu? | 5 test videosunda en çok 1 ms: yatay, dikey, döndürülmüş, HDR, değişken kare hızı |
| Cümle yarım kalıyor mu? | bu videolarda 20 cümlenin 0'ı |
| Türkçe kelime ne kadar yanlış? | insanların okuduğu 2.166 kelimede %10,9 ([FLEURS](https://huggingface.co/datasets/google/fleurs)), harfte %3,3 |
| Kesim gerçek konuşmayı bozuyor mu? | üç konuşmanın 10 dakikasında, yeniden dinleyince kesim yanındaki kelimelerin %8,9'u, diğerlerinin %5,5'i farklı çıktı. Yani biraz: kesim yerlerini dinle |
| Ne kadar sürüyor? | 3 dakikalık konuşma: döküm 12, işleme 38 saniye |

## Sınırlar

- On Türkçe kelimeden biri düzeltme ister, çoğu ad ve ek.
- Tek konuşmacı, tek kayıt. Müzik ve üst görüntü yok. Kayıt 30 dakikayı geçmesin.
- **Mac'inden ne çıkar:** Claude ile kullanırsan söylediklerinin metni Claude'a gider, çünkü kesimleri o seçer. Görüntü ve ses gitmez.

Çiğdem Gökdaş, Claude Code ile yaptı. Bozulan bir şey olursa `check` çıktısıyla [issue aç](https://github.com/cigdem-gokdas/talk2reel/issues).

[Apache 2.0](LICENSE). Görseldeki konuşma: [Wikidata Istanbul 2022, Hakan Özdemir](https://commons.wikimedia.org/wiki/File:Wikidata_Istanbul_2022_-_A%C3%A7%C4%B1l%C4%B1%C5%9F_B%C3%B6l%C3%BCm%C3%BC,_Hakan_%C3%96zdemir_(1._G%C3%BCn,_T%C3%BCrk%C3%A7e).webm), Wikimedians of Turkic Languages User Group, CC BY 3.0; burada kırpıldı ve altyazı eklendi.
