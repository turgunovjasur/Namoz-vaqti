# Yordamchi kitoblar serveri

«Manbalar» katalogi [qa-assistant.uz/yordamchi/books/catalog.json](https://qa-assistant.uz/yordamchi/books/catalog.json) manzilida. PDF va hadislar JSON fayli katalog bilan bir HTTPS papkasida.

## Yangi kitob chiqarish

1. Kitobning PDF va tekshirilgan hadislar korpusini `shared/yordamchi_content/books/NasihatBooks/` ichiga joylang. [Korpus tayyorlash](docs/nasihat-kitob-parchalash.md).
2. `catalog.json` ro‘yxatiga `id`, `title`, `author`, `translator`, `description`, `pdf`, `corpus` maydonlari bilan yozuv qo‘shing. Har kitobga doimiy ID va alohida fayl nomlari bering. ID va fayl asosida kichik lotin harflari, raqam, chiziqcha va pastki chiziq ishlatiladi. Telefonda mavjud kitob uchun fayl nomlari saqlanishi kerak.
3. Tekshirilgan yangi fayllar va yangilangan katalogning SHA-256 qiymatlarini `shared/yordamchi_content/manifest.json`ga kiriting. `python3 scripts/publish_books.py` manbalarni tekshiradi.
4. Serverga SSH kirishi bor Mac’da `python3 scripts/publish_books.py --publish` buyrug‘ini bajaring. Skript katalogda ko‘rsatilgan fayllarni yangi papkaga yuboradi, serverda nusxalarini tekshiradi va butun ro‘yxatni bitta amal bilan e’lon qiladi.
5. Telefonda «Manbalar»ni oching yoki ro‘yxatni pastga torting. Kitob foydalanuvchi «Yuklab olish»ni bosganda telefoniga saqlanadi.

## Server tuzilishi

`/opt/namoz-vaqti/yordamchi/` ichida `deploy/compose.yaml` va `deploy/books.Caddyfile` nusxalari turadi. `yordamchi-books-1` konteyneri `public/current` orqali tanlangan nashr fayllarini faqat o‘qish uchun ochadi. Oldingi nashrlar `public/releases/` ichida turadi. Qaytarish uchun avvalgi nashrga yangi ramziy havola yarating va uni `mv -Tf` bilan `public/current` o‘rniga qo‘ying.

HTTPS kirish nuqtasi QA serverining Caddy xizmatida. `/opt/qa-assistant/Caddyfile` ichidagi `qa-assistant.uz` blokida quyidagi marshrut saqlanishi kerak.

```caddyfile
handle_path /yordamchi/books/* {
    reverse_proxy 172.18.0.1:18087
}
```

Konteyner sozlamalarini o‘zgartirish uchun serverdagi `/opt/namoz-vaqti/yordamchi` papkasida `docker compose -f compose.yaml up -d` ishlatiladi. Yangi kitob chiqarishda xizmatni qayta ishga tushirish shart emas.

Telegram bot to‘xtatilgan, avtomatik restart o‘chirilgan. Eski bot kodi `/opt/namoz-vaqti/backups/retired-bot-n80pluwy/` ichida. Avvalgi PostgreSQL bazasi va uning volume’i saqlangan. Yordamchi kitoblarni statik fayllardan tarqatadi.

## Hisob uchun Gemini ovoz tahlili

`deploy/ledger-voice/server.py` bitta M4A yozuvini qabul qiladi va transkript hamda aytilgan bandlarni qaytaradi. Audio server diskiga yozilmaydi. iPhone har bir yozuvdan bitta qoralama tuzadi va tasdiqlashni telefonda bajaradi.

Ovoz xizmati uchun serverdagi `.env` fayliga `GEMINI_API_KEY`ni kiriting. Standart model `gemini-3.5-flash-lite`. Gemini kaliti konteyner muhitida saqlanadi.

Bitta IP manzilidan 60 soniyada 6 ta, butun xizmat bo‘yicha oxirgi 24 soatda 200 ta tahlilga ruxsat beriladi. Bir vaqtda 4 tagacha so‘rov ishlanadi. Limit tugasa, server HTTP 429 va `Retry-After` qaytaradi. Hisoblagichlar bitta konteyner xotirasida saqlanadi va xizmat qayta ishga tushganda yangilanadi. 18088-port ichki tarmoqda Caddy orqali xizmat qiladi. Caddy foydalanuvchining IP manzilini backend’ga uzatadi.

Compose fayli yoniga `ledger-voice/` katalogini joylashtiring. Xizmatni `docker compose -f compose.yaml --profile voice up -d --build ledger-voice` bilan ishga tushiring. Tashqi Caddy xizmatining mavjud `qa-assistant.uz` blokiga quyidagi yo‘l qo‘shiladi.

```caddyfile
handle_path /yordamchi/voice/* {
    reverse_proxy 172.18.0.1:18088
}
```

iOS 18 yoki yangiroq versiyada **Hisob → Hisob sozlamalari → Ovoz orqali hisob qo‘shish**ni yoqing va mikrofonga ruxsat bering. Bosh ekrandagi kichik yoki o‘rta Hisob vidjetida **Ovozli yozuv**ni bosib yozing va yana bosib tugating. Action Button ham kerak bo‘lsa, **Sozlamalar → Action Button → Shortcut → Hisobga ovozli yozuv**ni tanlang. Qulf ekranida yozish uchun Yordamchi’ning Live Activities ruxsati yoqilgan bo‘lishi kerak. Tugmani bosib ushlab yozing, yana bosib ushlab yoki yozuv indikatoridagi tugma orqali tugating. Qulfdagi yozishni telefon qayta yoqilgandan keyingi birinchi qulf ochilishidan so‘ng sinang.
