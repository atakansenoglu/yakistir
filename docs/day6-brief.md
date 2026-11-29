# Gün 6: sadeleştirme (Atakan onayladı, 29 Kasım)

Ürün yönü: olabildiğince basit, hızlı, kullanıcı dostu. Sadece ana akış; gizlilik ön planda. Yeni özellik yok.
Her madde ayrı, kendi içinde biten bir commit olsun (her commit'ten sonra derleme geçsin; Mac uykuya geçerse yarım iş kalmasın).
**İkon yapma** (Atakan kendi görselini gönderecek). Backend değişmez.

1. **İnceleme düzeltmeleri**
   - Kilit / uygulama değiştirici örtüsü fullScreenCover ve sheet'lerin de üstünde olmalı: yüksek windowLevel'lı ayrı bir UIWindow.
   - Örtü arka planı opak (material değil).
   - Üretimi `beginBackgroundTask` içine al; sonuç dosyalarını `.completeUnlessOpen` ile yaz (telefon kilitlenirse sonuç kaybolmasın).
   - Profil fotoğrafı değişince eski dosyayı, ona bağlı TryOn varken silme.
   - Kota (503 quota) mesajı "Yarın tekrar dene" demesin: "Şu an çok yoğun, birazdan tekrar dene."
   - `!profile.photoUsable` iken "Yeniden üret" pasif.
2. **Face ID 5 dk tolerans:** arka plandan 5 dakika içinde dönüşte tekrar sorma.
3. **Tek ana ekran** (RootTabView yerine `HomeView`, NavigationStack):
   - büyük "Kıyafet dene" düğmesi
   - altında yatay "Son denemeler" şeridi (dokununca sonuç; "Tümünü gör" → geçmiş listesi)
   - sağ üstte kişi simgesi → Profil
   - küçük "🔒 Yalnızca bu telefonda" rozeti; dokununca gizlilik metni (aşağıda).
4. **Ekle + dene tek akış:**
   - "Kıyafet dene" → kaynak (Son ekran görüntüsü / Kamera / Galeri / Panodan yapıştır) ve son kıyafetler satırı (tekrar kullanmak için).
   - Vision kırpma otomatik uygulanır; küçük "Düzelt" düğmesi mevcut kırpma editörünü açar.
   - garmentType çipleri (tek dokunuş) ve küçük "Görselde birden çok parça mı var?" bağlantısı (not alanını açar).
   - "Dene" ile üretim hemen başlar; Garment otomatik kaydedilir.
   - Kullanılabilir profil fotoğrafı yoksa önce profil fotoğrafına yönlendir.
5. **Profil:**
   - Sadece fotoğraf zorunlu; boy/kilo isteğe bağlı.
   - Göğüs/bel/kalça, vücut tipi, ten tonu "Ayrıntılar" (DisclosureGroup) altında.
   - "Gizlilik" bölümü: gizlilik metni, Face ID anahtarı, "Tüm verileri sil".
6. **Bekleme ekranı:** "Fotoğrafın işleniyor, saklanmıyor." satırı.
7. **Tek sayfa karşılama** (yalnızca ilk açılışta):
   - Başlık "Yakıştır ✨"
   - Metin "Beğendiğin kıyafetin fotoğrafını ekle, saniyeler içinde üstünde gör."
   - 🔒 gizlilik metni
   - Bir sabitten okunan isteğe bağlı kişisel not satırı (boş = gizli)
   - "Başla" düğmesi → profil fotoğrafı.

8. **Renk teması (Atakan, 29 Kasım):**
   - İki tema: "Pembe" (varsayılan) ve "Mavi".
   - Pastel, göz yormayan tonlar.
     - Pembe: zemin #FFF7F9, yüzey #FDEDF2, vurgu #E58FAA, metin #3A2E33.
     - Mavi: zemin #F5F9FD, yüzey #E8F1FA, vurgu #6FA3D6, metin #2B333B.
   - Karanlık modda aynı vurgu biraz koyulaştırılmış, zemin koyu gri.
   - Tüm ekranlar tek bir `Theme` (Environment) üzerinden renk alsın; sabit renk kalmasın. Vurgu rengi `.tint` ile uygulansın.
   - Profil > "Görünüm" bölümünde tema seçici: "Pembe" ve "Mavi" (iki renk dairesi). Seçim `@AppStorage` ile saklanır.
   - Arayüzde "kadın/erkek" yazmaz, sadece renk adları görünür.

**Gizlilik metni:** "Fotoğrafların yalnızca bu telefonda saklanır. Sadece deneme anında görseli oluşturmak için şifreli bağlantıyla gönderilir; sunucumuz hiçbir şeyi kaydetmez."

Bitince (ya da durursan) commit hash'lerini ve kalanları yaz. Telefona kurma; Atakan test edecek.
