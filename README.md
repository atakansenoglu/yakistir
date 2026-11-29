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

Gizlilik: görseller ve ölçüler loglanmaz, saklanmaz. Loga yalnız süre, model, kategori ve hata kodu yazılır.

### Vercel kurulumu

- Root Directory: `backend`, Framework Preset: Other.
- Ortam değişkenleri: `GEMINI_API_KEY` (zorunlu), `APP_SHARED_KEY` (zorunlu, uzun rastgele değer),
  `GEMINI_MODEL` (varsayılan `gemini-nano-banana-2.1`), `GEMINI_API_REVISION` (varsayılan `2026-05-20`),
  `GEMINI_THINKING_LEVEL` (isteğe bağlı: minimal | low | medium | high; boşsa model varsayılanı),
  `USD_TRY_RATE` (isteğe bağlı sabit kur; boşsa open.er-api.com günlük kuru, 6 saat önbellek),
  `DAILY_LIMIT` (varsayılan 60, örnek başına ve bellekte; asıl tavan AI Studio harcama sınırı).

### Yerel

```sh
cd backend
npm install
npm test
APP_SHARED_KEY=dev MOCK=1 npx tsx scripts/dev-server.ts   # http://localhost:3000/lab/
GEMINI_API_KEY=... APP_SHARED_KEY=dev npx tsx scripts/dev-server.ts   # gerçek model
```
