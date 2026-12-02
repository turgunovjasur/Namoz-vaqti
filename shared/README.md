# Yordamchi kontenti

Qur’on matni, tarjimalar, shriftlar va namoz hududlari iOS bilan tarqatiladi. Asl matn va litsenziyalarni resurslar bilan birga saqlang.

`yordamchi_content/books/NasihatBooks/` ichida katalog, PDF va nasihat korpuslari turadi. Kitob fayllari [serverga chiqariladi](../DEPLOYMENT_QA_SERVER.md).

`yordamchi_content/manifest.json` tasdiqlangan fayllarning SHA-256 qiymatlarini saqlaydi. Manbani tekshirgach manifestni ham yangilang.

[Mobil qoidalar misollari](tests/mobile-rules.json) iOS va kelajakdagi Android testlari uchun umumiy. Jadval kaliti hududning `slug` qiymati va Toshkent vaqtidagi `yyyy-MM` oyidan tuziladi. Namoz qatori sanasi `dd.MM.yyyy`, eslatma sanasi `yyyy-MM-dd` shaklida. Summa butun tiyinda saqlanadi. Haftalik eslatmada yakshanba 1, dushanba 2 va shanba 7. iOS mobil tekshiruvi misollarni ilova modellari bilan solishtiradi.
