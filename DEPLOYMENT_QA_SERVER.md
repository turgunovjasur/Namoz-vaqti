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
