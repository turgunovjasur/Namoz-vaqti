# Yordamchi tuzilishi

SwiftUI ilovasi va Xcode loyihasi `ios/` ichida. `Qori/Features` har bir menyuning ekranlari, modellari va xizmatlarini saqlaydi. Ilova va vidjetning umumiy kodi `ios/Shared` ichida. `Qori` mavjud target nomi va saqlangan ilova identifikatoridir.

Qur’on matni, shriftlar va namoz hududlari `shared/yordamchi_content` ichida. Xcode bu resurslarni ilova bilan tarqatadi. Kitob PDF va hadislar korpusi shu papkadan alohida HTTPS xizmatiga chiqariladi.

«Manbalar» ochilganda NasihatStore serverdagi katalogni oladi va ro‘yxatni telefonda saqlaydi. «Yuklab olish» bitta kitobning PDF va JSON faylini vaqtinchalik papkaga oladi. Ikkala fayl tekshirilgach kitob mahalliy kutubxonaga qo‘shiladi. Navbat, tarix va saqlangan nasihatlar telefonda yuritiladi.

Server faqat statik fayllarni tarqatadi. [Server va nashr tartibi](../DEPLOYMENT_QA_SERVER.md).
