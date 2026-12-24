# Yordamchi — Android

Telegram orqali tarqatiladigan fayl — `output/android/Yordamchi-1.3.apk`. Minimal tizim Android 8.0 (API 26). Ekranlar telefondagi Android System WebView orqali ochiladi. Qur’on matnlari, tajvid shriftlari, ikkita kitob va hududlar ro‘yxati APK ichiga joylanadi. Hisob, eslatma va o‘qish ma’lumotlari ilovaning xususiy papkasida saqlanadi.

Yangilash uchun APKni o‘rnatilgan Yordamchi ustiga oching va «Yangilash»ni tanlang. Eski ilovani o‘chirmang va ma’lumotlarini tozalamang. Android yangilashni rad etsa, o‘rnatilgan versiya va imzo mosligini tekshiring.

## Qori

**Mushaf**da oyatni bosib turing va **Tinglash**ni tanlang. Faqat tanlangan oyat ijro etiladi. **To‘xtatish**ni bossangiz, panelni yopsangiz yoki boshqa oyatni tanlasangiz, qiroat to‘xtaydi. Qorini **O‘qish sozlamalari → Qiroat** bo‘limida tanlang. Audioni yuklash uchun internet kerak.

## APK yig‘ish

JDK 17 yoki 21, Python 3.9+, Android SDK Platform 35 va Build Tools 35.0.0 kerak. Loyiha ildizida quyidagi buyruq APKni yig‘adi, tekislaydi va imzosini tekshiradi.

```sh
python3 android/build.py --sdk "$ANDROID_HOME" --jdk "$JAVA_HOME"
```

Birinchi yig‘ishda `android/.signing/` ichiga maxfiy imzolash kaliti va paroli yoziladi. **Keyingi yangilanishlar uchun bu papkaning yopiq zaxira nusxasini saqlang.** U Git va APK tarkibiga kirmaydi. Yangilanish chiqarishda shu kalitdan foydalaning va manifestdagi `versionCode`ni oshiring.

## Jadval va bildirishnomalar

Ilova iOS bilan bir xil namoz xizmatidan tanlangan hududning jadvalini oladi. Olingan oylar keyin oflayn ochiladi. Toshkent shahrining 2026-yil noyabr – 2027-yil fevral jadvallari paketga ham kiritilgan. Qiroat audiosi EveryAyah orqali eshittiriladi.

Xabarlar uchun Android bildirishnoma ruxsatini so‘rashi mumkin. Aniq vaqt talab qiladigan signallar uchun qurilmaning «Signallar va eslatmalar» ruxsatini yoqing. Android aniq vaqtga ruxsat bermasa, tizim xabarni kechiktirishi mumkin. Rejalashtirilgan xabarlar telefon qayta ishga tushirilganda tiklanadi.
