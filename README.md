# Yakıştır

AI destekli sanal giysi deneme: iOS uygulaması (`ios/`) ve onun önündeki durumsuz backend (`backend/`).
Plan: https://claude.ai/artifact/1X1PiHeR3VtFdJDZcoHTxL

## Backend (Vercel)

- `POST /api/tryon` — multipart: `person`, `garment` (JPEG/PNG/WebP/HEIC, en fazla 2 MB, yaklaşık 1024 px),
  `garmentType` (`outerwear` | `shirt` | `tshirt` | `sweater` | `trousers` | `skirt` | `shorts` | `dress`; eski `category` da kabul edilir), isteğe bağlı `garmentNote` (en fazla 80 karakter), `heightCm`, `weightKg`, `bustCm`, `waistCm`, `hipCm`,
  `bodyType`, `skinTone`. Header: `x-app-key`. Yanıt: görselin kendisi; `X-Duration-Ms`, `X-Model`.
  Hata: `{ "error": { "code", "message" } }` (401, 400, 422 model reddetti, 429 günlük sınır, 502, 504).
- `GET /api/health` — sunucu ayarlı mı.
- `GET /api/prompt` — varsayılan prompt şablonu (anahtar ister).
- `/lab/` — geliştirici test sayfası ve kapı skoru.
- `POST /api/tag` (v2) — multipart `image` (gardırop parçası, ~768 px), isteğe bağlı `note`. Yanıt: `{ tags: { type, zone, colors, undertone, pattern, patternScale, fabric, fit, length, formality 1-5, warmth 1-5, waterproof, statement, styles, seasons } }`. Şema: `lib/wardrobe.ts`.
- `POST /api/outfits` (v2) — JSON: `items` (id + etiketler, fotoğraf yok), `weather` (`morningC`, `noonC`, `eveningC`, `rainProb`, `windKmh`), `occasion` (`office` | `casual` | `dinner` | `special`), isteğe bağlı `mood` (`relaxed` | `chic` | `bold`), `note`, `styleCard`, `liked`, `rejected`. Sunucu önce kural filtresini uygular, sonra stilist promptuyla 6 aday üretir, ikinci çağrı en iyi 3'ü seçer, kod yapıyı doğrular. Yanıt: `{ outfits: [{ itemIds, reason, scores }] }`. Prompt: `lib/outfit-prompt.ts` (`outfit-v1`).
- `/lab/outfits.html` (v2) — kombin laboratuvarı: 60 parçalık örnek gardırop, 15 senaryo, "Giyerdim" puanlaması.

Gizlilik: görseller ve ölçüler loglanmaz, saklanmaz. Loga yalnız süre, model, kategori ve hata kodu yazılır.

### Vercel kurulumu

- Root Directory: `backend`, Framework Preset: Other.
- Ortam değişkenleri: `GEMINI_API_KEY` (zorunlu), `APP_SHARED_KEY` (zorunlu, uzun rastgele değer),
  `GEMINI_MODEL` (varsayılan `gemini-nano-banana-2.1`), `GEMINI_API_REVISION` (varsayılan `2026-05-20`),
  `GEMINI_THINKING_LEVEL` (isteğe bağlı: minimal | low | medium | high; boşsa model varsayılanı),
  `USD_TRY_RATE` (isteğe bağlı sabit kur; boşsa open.er-api.com günlük kuru, 6 saat önbellek),
  `DAILY_LIMIT` (varsayılan 60, örnek başına ve bellekte; asıl tavan AI Studio harcama sınırı).
- v2 (isteğe bağlı): `GEMINI_TEXT_MODEL` (varsayılan `gemini-3.8-flash`), `GEMINI_CRITIC_MODEL`, `GEMINI_TAG_MODEL`, `OUTFIT_THINKING_LEVEL` (varsayılan low), `OUTFIT_DAILY_LIMIT` (100), `TAG_DAILY_LIMIT` (300).

### Yerel

```sh
cd backend
npm install
npm test
APP_SHARED_KEY=dev MOCK=1 npx tsx scripts/dev-server.ts   # http://localhost:3000/lab/
GEMINI_API_KEY=... APP_SHARED_KEY=dev npx tsx scripts/dev-server.ts   # gerçek model
```

## iOS uygulaması (`ios/`)

SwiftUI, iOS 17+, yalnız iPhone. Proje `ios/project.yml` dosyasından [XcodeGen](https://github.com/yonaskolb/XcodeGen) ile üretilir; üretilen `Yakistir.xcodeproj` da depoda durur.

### İlk kurulum

1. Xcode 16 veya üstü ve XcodeGen: `brew install xcodegen`
2. Uygulama anahtarı: `ios/Yakistir/Config/Secrets.example.xcconfig` dosyasını aynı klasöre `Secrets.xcconfig` adıyla kopyala, `APP_KEY` satırına Vercel'deki `APP_SHARED_KEY` değerini yaz. Bu dosya gitignore'da; asla commit etme. (xcconfig'te `//` yorum başlatır; adres yazacaksan `https:/$()/alan.adi` biçimini kullan.)
3. `ios/project.yml` değiştiyse: `cd ios && xcodegen generate`
4. Xcode'da `ios/Yakistir.xcodeproj` aç, Signing & Capabilities'te kendi takımını seç (proje şu an ücretsiz Personal Team ile imzalanıyor).

### Komut satırından

```sh
cd ios
xcodebuild -scheme Yakistir -destination 'platform=iOS Simulator,name=iPhone 16' build
xcodebuild -scheme Yakistir -destination 'platform=iOS Simulator,name=iPhone 16' test
```

### Telefona kurulum (ücretsiz hesap)

- iPhone'u Mac'e bağla, Xcode'da cihazı seçip Run'a bas.
- İlk kurulumda telefonda: Ayarlar > Genel > VPN ve Cihaz Yönetimi > geliştirici sertifikası > Güven.
- Ücretsiz hesapla imzalanan uygulama 7 gün sonra açılmaz; yeniden kurmak gerekir. Aynı anda en fazla 3 kendi uygulaman kurulu olabilir. Share Extension, App Groups, iCloud ve push bildirimi kullanılamaz.

### Yapı

- `Models/`: SwiftData modelleri `Profile`, `Garment`, `TryOn`.
- `Storage/`: `ImageStore` (Application Support/Images, NSFileProtectionComplete, yedeğe girmez), `ImageProcessing` (küçültme, kırpma, Vision ile kıyafet çerçeveleme), `PersonCheck` (profil fotoğrafında tam boy kişi kontrolü).
- `Networking/`: `TryOnAPI` (multipart istek, 70 sn zaman aşımı, hata kodları → Türkçe mesaj), `TryOnService` (sonucu kaydetme, aynı kıyafet+fotoğraf için önceki sonucu yeniden kullanma).
- `Security/`: Face ID / şifre kilidi ve uygulama değiştiricide içerik gizleme.
- `Views/`: Gardırop, Dene, Geçmiş, Profil sekmeleri ve ilk açılış rehberi.

Gizlilik: fotoğraflar ve ölçüler yalnız telefonda saklanır; deneme sırasında backend üzerinden modele gönderilir, backend saklamaz ve loglamaz. Profil sekmesindeki "Tüm verileri sil" her şeyi siler.
