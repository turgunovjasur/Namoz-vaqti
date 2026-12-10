# Nasihat uchun raqamlangan hadislar

Nasihat matni PDFdan aynan olinadi. AI ishlatilmaydi, matn qayta yozilmaydi va
qisqartirilmaydi. Roviy, hadis matni, shu raqam ostidagi boshqa rivoyatlar va
rivoyat manbasi birga saqlanadi. Faqat satr o‘tishlari va bo‘sh joylar birxillashtiriladi.

## Hozirgi kitob

Kanonik manba: `shared/yordamchi_content/books/NasihatBooks/riyozus_solihiyn.pdf`.
336 sahifadan 1 825 ta raqamlangan hadis ajratilgan. Raqamsiz muqaddima,
muallif tarjimayi holi va bob kirishlari nasihat korpusiga kiritilmaydi.

- Birinchi hadis `1/1`, PDF 4-sahifa: Umar (r.a.) rivoyat qilgan amallar va niyat haqidagi hadis.
- Eng uzun hadis `21/9`, PDF 8–12-sahifalar, 15 110 belgi; to‘liq saqlangan.
- Oxirgi hadis `1895/6`, PDF 335–336-sahifalar; «Imom Muslim rivoyati.» bilan tugaydi.
- Barcha 1 825 hadisning avvalgi IDsi saqlangan. Har yangi matn oldingi korpusdagi
  uzluksiz asl parcha bilan bir xil; 364 bob kirishi va oxirgi so‘ngso‘z chiqarilgan.
- PDF SHA-256: `f2732293766735e8abb8e08688ff5008754ed2efb3a61789fedec4e8b3226b43`.

Bu sonlar shu PDFga tegishli. Uning raqamlashidagi sakrashlar va takrorlar
tuzatilmaydi, yetishmagan hadislar yaratilmaydi. Masalan, `1283/14` dan `1352/1`
ga sakrash bor; ikki xil hadisning birinchi raqami `1231`. Ular alohida to‘liq
reference va ID bilan saqlanadi.

## Ajratish qoidasi

`scripts/build_book_corpus.py --structure hadith` rejimi:

1. Takroriy sahifa cheti yozuvlarini chiqaradi.
2. `1/1.`, `79/6`, `1043/3 .` kabi belgilardan hadis boshlanishini topadi.
   Satr o‘rtasidan boshlangan raqam ham taniladi.
3. Keyingi raqam yoki bob sarlavhasigacha matnni to‘liq oladi. Sahifa almashishi
   hadisni bo‘lmaydi. Rivoyat manbasi oldidan kesmaydi va uzunlik chegarasi qo‘ymaydi.
4. Bob sarlavhasi oldingi hadisni tugatadi; keyingi raqamgacha bo‘lgan bob
   kirishi va oyatlari nasihatga qo‘shilmaydi. Hadis ichidagi oyat/izohlar saqlanadi.
5. Kitob yakuni uchun tekshirilgan aniq `--end-before` belgisi ishlatilishi mumkin.
   Belgi aynan bir marta, to‘liq satrlar sifatida topilmasa skript xato beradi.
6. ID, reference, PDF boshlanish va tugash sahifalarini yozadi. Raqam topilmasa
   oddiy abzasni nasihatga aylantirish o‘rniga xato beradi.

Hozirgi korpusni qayta tayyorlash (`pdfplumber` kerak):

```sh
python scripts/build_book_corpus.py \
  shared/yordamchi_content/books/NasihatBooks/riyozus_solihiyn.pdf \
  shared/yordamchi_content/books/NasihatBooks/riyozus_solihiyn.json \
  --title 'Riyozus solihiyn (Solihlar gulshani)' --author 'Imom Navaviy' \
  --translator 'Anvar Ahmad' --structure hadith \
  --end-before 'Alloh taolo:
«Iymon keltirib, yaxshi amallar qilgan zotlarni esa iymon-e’tiqodlari sababli'
```

JSON yangilangach `shared/yordamchi_content/manifest.json` dagi uning SHA-256
qiymati ham yangilanadi. PDFning o‘zi o‘zgartirilmaydi. Yangi kitobning raqamlash,
bob va yakun chegaralari asl PDF bilan tekshiriladi; bu qoida ixtiyoriy kitobning
mazmunini tushunib ajratadigan algoritm emas. `auto`, `numbered`, `paragraphs`
umumiy rejimlari boshqa iste’molchilar uchun avvalgi xatti-harakatini saqlaydi.

## iPhone ilovasida

Raqamlangan kitoblarda yaroqli hadis raqami navbatga olish uchun ishlatiladi. Buxoriyning 1-jildida har bir raqamlangan bob alohida nasihat bo‘lib, PDFdagi tartibda beriladi. Har kitobning hadislari
reference dagi birinchi raqam bo‘yicha son sifatida tartiblanadi (`2` — `10` dan
oldin). Birinchi raqam teng bo‘lsa, manbadagi tartib saqlanadi. Tasodifiy tanlash
mavjud emas; eski `random` sozlamasi `sequential` sifatida o‘qiladi.

Bir nechta kitob tanlansa, ular navbatlashadi; har birining hadis tartibi alohida
saqlanadi. Uchta o‘qilmagan nasihat, interval, kun oralig‘i, o‘qilganlik tasdig‘i
va bildirishnoma qoidalari avvalgidek ishlaydi. Barcha hadislar tugab, o‘qilmaganlari
tasdiqlangach yangi aylanish intervaldan keyin boshlanadi.

Yangilanishda eski muqaddima kabi raqamsiz navbat elementlari chiqariladi,
kelajakdagi tanlovlar ketma-ket qayta tuziladi. Oldin ko‘rsatilgan yaroqli hadisning
IDsi va o‘qilganlik holati saqlanadi. Foydalanuvchining saqlanganlari o‘chirilmaydi;
mos ID/reference mavjud bo‘lsa telefondagi korpusdan to‘liq matn olinadi.
Migratsiya bir marta bajariladi. Avval o‘rnatilgan kitob oflayn ishlashda davom
etadi. «Manbalar» serverdagi katalogni yangilaydi. Kitobning PDF va korpusi
«Yuklab olish» bosilganda olinadi. [Kitobni serverga chiqarish](../DEPLOYMENT_QA_SERVER.md).

Kartada to‘liq matn, kitob nomi, muallif, hadis raqami va PDF sahifasi ko‘rinadi.
Bildirishnomada qisqa boshlanishi, ilova ichida esa to‘liq matn ochiladi.

## Imom al-Buxoriy, «Al-Jomi’ as-sahih», 1-jild

Zokirjon Ismoil tarjimasi, Toshkent, 1991. 403 sahifali PDF o‘z holida tarqatiladi. Bu nashrda boblar raqamlangan, rivoyatlarga alohida hadis raqami berilmagan. `al_jomi_as_sahih_1.json` ichida rivoyatlar asl tartibda saqlanadi. Har yozuvning `chapter` maydonida bosma sarlavha, `page_start` va `page_end` maydonlarida PDF sahifalari bor. Bobdan oldingi rivoyatlarda bo‘lim sarlavhasi ishlatiladi. `reference` bo‘sh qoladi. Ichki ID manbadagi joylashuvga asoslangan.

Yuklanadigan korpusda 403 sahifalik o‘zbekcha PDFdan ajratilgan 1 917 ta rivoyat bor. Bob muqaddimasi, unga dalil sifatida keltirilgan iqtibos va oldingi hadisga qisqa havola rivoyatlar korpusiga kiritilmagan. Savol-javoblar, roviy qo‘shgan davom va boshqa betga o‘tgan matn shu rivoyat ichida saqlanadi. Chegaralarni qiyoslashda arabcha bob muqaddimalari va raqamlangan rivoyatlar tartibidan foydalanilgan. Matn va sahifa raqamlari o‘zbekcha PDFdan olinadi. [Arabcha nashr](https://github.com/OpenITI/0275AH/tree/master/data/0256Bukhari/0256Bukhari.Sahih) · [Raqamlangan qiyosiy nashr](https://sunnah.com/bukhari)

6-betdagi Maozning gapi bobga kirishda keladi. Rivoyatlar korpusida shu bobdagi besh asos sanalgan rivoyat bor. 169-betda Jobirning rivoyati sarimsoq haqidagi savol va javob bilan birga beriladi. 183-betda bir abzas ichidagi Anas va Sahlning ikki rivoyati alohida beriladi.

Eski korpusning SHA-256 qiymati va ajratish chegaralari `ios/Qori/Resources/bukhari-v1-boundaries.json` faylida. Ilova avval yuklangan 2 373 yozuvli korpusni oflayn ochganda shu jadvaldan foydalanadi. Birlashtirilgan qismlarga qo‘yilgan xatcho‘plar to‘liq rivoyatga bog‘lanadi. Avval o‘qilgan yoki ataylab saqlangan bob izohi tarix yoki saqlanganlarda qoladi. Navbatdagi tasdiqlanmagan parcha chiqariladi.

`pytest tests/test_shared_content.py` bu nashrdagi har bir rivoyatning matnini PDFdan boshlanish va tugash sahifalari orasida asl tartibida qidiradi (`pdfplumber` kerak). `NasihatChecks`ga ixtiyoriy `--legacy-corpus <eski-json>` berilsa, eski yuklamadan tiklangan barcha rivoyatlar yangi korpus bilan solishtiriladi.

### Nasihatni bob bo‘yicha berish

Ilova 1 262 ta raqamlangan `-bob` sarlavhasining har biridan bitta nasihat tuzadi.
Masalan, birinchi nasihat 1–5-betlardagi yetti rivoyatni qamrab oladi. 6-betda
«Iymon kitobi» yana «1-bob»dan boshlanadi. Bob ichidagi kirish, dalillar va
rivoyatlar birga o‘qiladi. Bo‘limning birinchi bobidan oldingi kirish shu bobga
qo‘shiladi. 141-betda 66-bob sarlavhasining «bb-bob» shaklidagi takrori tushirilgan.

`python3 scripts/build_bukhari_chapters.py` asl PDF va yuklanadigan korpusdan
`ios/Qori/Resources/bukhari-chapters.json` jadvalini tayyorlaydi. Jadval bob
sarlavhalari, sahifalar, qo‘shimcha matn va rivoyat IDlarini saqlaydi. Ilova
eski yuklamalardan ham boblarni oflayn yig‘adi. Bir bobdagi bir nechta rivoyatga
qo‘yilgan xatcho‘plar shu bobga bog‘lanadi. Navbatdagi takroriy yetkazmalar
birlashtiriladi.
