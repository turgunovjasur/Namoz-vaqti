# Yordamchi — iPhone

## Eslatmalar

**Kalendar** ochilganda bugungi kun tanlanadi. Yashil nuqtalar eslatmali kunlarni ko‘rsatadi. Sanani bosing: uning ostida shu kunning bir martalik va takroriy eslatmalari vaqt tartibida chiqadi. Eslatma qatoridan tafsilotlarni ochish, vaqtini tahrirlash va o‘chirish mumkin. Vaqtlar Toshkent bo‘yicha ko‘rsatiladi.

**Eslatma qo‘shish** tanlangan kun uchun forma ochadi. **Qachon** orqali sanalar, har kunlik yoki hafta kunlari bo‘yicha takrorlash belgilanadi. **Vaqt** oynasida aniq soat yoki namozdan oldingi yoki keyingi vaqt tanlanadi. **Saqlash** tanlovlarni telefonga yozadi.

**Ro‘yxat yaratish** oynasida ro‘yxat nomi va mahsulotlar birga kiritiladi. **Ro‘yxatni tahrirlash** orqali nomlarni o‘zgartirish, mahsulot qo‘shish yoki olib tashlash mumkin. Ro‘yxat ichida mahsulot ustiga bosish uni olingan deb belgilaydi. Ro‘yxatning **Eslatma** tugmasi yoqilsa, unga ham **Qachon** va **Vaqt** belgilanadi. Jadvalni saqlagach, kalendardagi qator yoki bildirishnoma tegishli ro‘yxatni ochadi. Eslatma vaqti o‘tganda mahsulotlarning belgilari saqlanadi. Yuqoridagi qidiruv eslatma nomi, izoh, ro‘yxat yoki mahsulot nomi bo‘yicha ishlaydi.

Bildirishnoma kelishi va ovoz kelishi — faqat Eslatma sozlamalaridagi umumiy
sozlamalar. Har bir eslatmada alohida bildirishnoma tugmasi yo‘q. Oldingi
versiyadagi alohida belgilar e’tiborga olinmaydi. Sozlamalarda ham «Saqlash»
bosilmaguncha o‘zgarishlar qo‘llanmaydi; «Yopish» ularni bekor qiladi.

Ma’lumotlar xususiy Application Support/Eslatmalar/reminders.json faylida atomik
saqlanadi. Internet va server kerak emas; namozga bog‘lash uchun Namoz bo‘limida
tanlangan hudud va tegishli oyning jadvali yuklangan bo‘lishi kerak. Jadval yo‘q
bo‘lsa eslatma saqlanadi, ro‘yxatda «Jadval kutilmoqda» ko‘rinadi. Uni shu
holatda ham tahrirlash yoki o‘chirish mumkin. Fayl buzilsa eski ma’lumot yozib
yuborilmaydi, xato ko‘rsatiladi.

Bildirishnoma ruxsati rad etilganda ham saqlash ishlaydi. Sozlamalarda ruxsat,
ovoz, tayyorlangan xabarlar soni va oxirgi xabar sanasi ko‘rinadi. Eng yaqin
20 tagacha shaxsiy xabar rejalashtiriladi; navbat ilova ochilganda va ma’lumot
o‘zgarganda yangilanadi. Shuning uchun cheksiz muddat fon ishlashi va’da qilinmaydi:
keyingi xabarlarni tayyorlash uchun ilovani vaqti-vaqti bilan oching. Bu bo‘lim
yoqilganda Namoz xabarlariga 40, Nasihatga 3 o‘rin qoldiriladi; mavjud navbat
hisobga olinadi. Bildirishnomani bosish tafsilotlarni ochadi; unda bajarish yoki
keyinga surish amallari yo‘q.

Bo‘lim Mening menyularim orqali yashirilsa xabarlari to‘xtaydi, ma’lumotlari
qoladi. `qori-namoz://eslatmalar` bo‘limni ochadi. Vidjet vaqti o‘tgan eslatmalarni
o‘qish uchun ko‘rsatadi; uning ustiga bosish bo‘limni ochadi.

Tekshirish: `bash ios/scripts/check-reminders.sh`; UI testi:
`xcodebuild -project ios/Qori.xcodeproj -scheme HisobChecks -destination 'platform=iOS Simulator,id=SIMULATOR_UDID' -only-testing:HisobUITests/ReminderUITests test`.

Chizmalar va haqiqiy ekranlar: `output/ui/eslatmalar-date-browser-2026-11-13/`.

Mac’da Xcode orqali `Qori.xcodeproj`ni oching. `Qori` sxemasini, so‘ng iPhone simulyatorini tanlang va **Run (⌘R)** bosing. Ilova iOS 16 va undan yangi tizimlarga mo‘ljallangan. Shaxsiy iPhone’da sinash uchun **Signing & Capabilities → Team** bo‘limida Apple akkauntingizni tanlang. Imzo uchun kerak bo‘lsa, o‘zingizga tegishli noyob Bundle Identifier kiriting.

**Barcha suralar** oynasida sura nomini bosib o‘qishni boshlang. Yonidagi **+** uni tanlanganlarga qo‘shadi. **Davom etish** oxirgi o‘qilgan sura va oyatni ochadi. Sura ichida ekranni bosing va **Oyatga o‘tish** orqali oyat raqamini kiriting. Arabcha matn, o‘zbekcha tarjima va sozlamalar internetsiz ishlaydi. Sozlamalardagi Fotiha namunasi va o‘qish ekrani bir xil shrift va o‘lchamlardan foydalanadi.

**Mushaf**da oyatni bosib turing va **Tinglash**ni tanlang. **Oyatma-oyat** ko‘rinishida oyat yonidagi ▶ tugmasini bosing. Faqat tanlangan oyat ijro etiladi. Mushafda **To‘xtatish**ni bossangiz, panelni yopsangiz yoki boshqa oyatni tanlasangiz, qiroat to‘xtaydi. Qorini **O‘qish sozlamalari → Qiroat** bo‘limida tanlang. Audioni yuklash uchun internet kerak.

Arabcha matn — [Tanzil Project](https://tanzil.net/download/), Usmoniy va Imloviy nusxalar. Litsenziya qaydlari matn fayllarida saqlangan. Rangli tajvid barcha 114 sura uchun oflayn ishlaydi. Oyatlar [QUL V4 so‘z kodlari](https://qul.tarteel.ai/resources/quran-script/47) va V4 sahifa jadvalidan tuzilgan. Har bir sahifa [Quran Foundation QCF V4](https://api-docs.quran.foundation/docs/tutorials/fonts/font-rendering/) shrifti bilan ochiladi. Imloviy yozuvda Amiri Quran Colored (OFL) ishlatiladi. O‘zbekcha tarjima — Muhammad Sodiq Muhammad Yusuf, [Tanzil](https://tanzil.net/trans/), notijoriy foydalanish uchun. Tijoriy tarqatish alohida ruxsat talab qiladi. Qiroatlar [EveryAyah](https://everyayah.com/) orqali tinglanadi.


## Vidjetlar

**Sozlamalar → Vidjetlar** orqali umumiy galereya ochiladi. Namoz, Eslatmalar va Nasihat uchun kichik, o‘rta va katta o‘lchamlar bor. Hisob uchun kichik va o‘rta o‘lchamlar mavjud. Jami 11 ta ko‘rinish bor.
Qori uchun vidjet yo‘q. Galereya odatda haqiqiy ma’lumotni ko‘rsatadi;
**Namunaviy ko‘rinish** tugmasi namuna matnlarni alohida yoqadi.

**Vidjetlar ko‘rinishi → Tizim / Yorug‘ / Qorong‘i** barcha bosh ekran
vidjetlarining rangini belgilaydi. Bu tanlov ilova ko‘rinishidan mustaqil;
standart **Tizim** telefon rejimiga moslashadi. Galereya tanlovni darhol
ko‘rsatadi, bosh ekrandagi yangilanish vaqtini WidgetKit belgilaydi. Tanlov
App Group ichida saqlanadi va ilova qayta ochilganda qoladi.
Simulyatorsiz saqlash tekshiruvi: `bash ios/scripts/check-widget-appearance.sh`.

- Kichik Namoz vijjeti hudud, yaqin namoz nomi va vaqtini ko‘rsatadi.
  O‘rta va katta vijjetlarda namoz nomi, vaqti va «Qoldi: 4 soat 3 daqiqa»
  yozuvi markazga tekislanadi. Katta vijjetda bugungi jadval ham beriladi
  va yaqin namoz qatori ajratiladi. iOS 18+ da tizim matnni har daqiqada yangilaydi.
  iOS 16–17 da besh daqiqalik timeline nuqtalari ishlatiladi; ularni qo‘llash
  vaqtini iOS belgilaydi. Har 10 soniyada extensionni uyg‘otadigan taymer yo‘q.
- Hisob vidjeti qo‘lda yozuv qo‘shishni ochadi. iOS 18+ da ovozli hisob yoqilsa, kichik va o‘rta vidjetda **Ovozli yozuv** tugmasi ham chiqadi.
  `qori-namoz://hisob/add` sovuq va ochiq ilovada yangi yozuv oynasiga olib boradi.
- Eslatmalar: hozirgi vaqtdan oldingi eng so‘nggi eslatma. Kichikda izoh yo‘q,
  kattasida izoh bor; eng kattasida so‘nggi to‘rttasi. Belgilash tugmalari yo‘q.
- Kichik Nasihat: vaqti kelgan, o‘qilmagan nasihatlar soni («1 ta», «2 ta»).
  Nol bo‘lsa faqat ochiq kitob belgisi. Katta o‘lchamlar oxirgi matnlarni ko‘rsatadi.

Simulyatorda ham standart lokal imzo kerak: ilova va kengaytma hudud hamda vaqt
tuzatmalarini umumiy Keychain guruhidan, jadvalni App Group papkasidan oladi.
`CODE_SIGNING_ALLOWED=NO` bilan guruh ruxsati bo‘lmaydi. Xcode Run yoki
`xcodebuild ... CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- build` ishlating.
Bu simulyator uchun lokal imzo; pulli tarqatish hisobini talab qilmaydi.

## Kod tuzilishi

`Qori/App` — ilova kirish nuqtasi; `Qori/Features/Namoz`, `Qori/Features/Qori`
va `Qori/Features/Nasihat` — alohida funksiyalar. `Qori/DesignSystem` — ranglar.
`Shared/Prayer` — app va vidjetning umumiy Swift kodi; `QoriWidget` — timeline.
Qur’on va kitob manbalari `../shared/yordamchi_content`da. [Loyiha tuzilishi](../docs/architecture.md).

«Manbalar» har ochilganda HTTPS orqali yangi katalogni so‘raydi. Oflayn bo‘lsa oxirgi ro‘yxat, birinchi ishga tushishda esa boshlang‘ich katalog ko‘rinadi. «Yuklab olish» bosilganda tanlangan kitobning PDF va hadislar JSON fayli yuklanadi. Tekshiruvdan o‘tgan kitob telefonda oflayn ishlaydi. [Yangi kitobni serverga chiqarish](../DEPLOYMENT_QA_SERVER.md).

## Takrorlanadigan tekshirish

Repository ildizidan, mavjud simulyator UDIDsi bilan:

```bash
xcodebuild -project ios/Qori.xcodeproj -scheme Qori -configuration Debug \
  -destination 'platform=iOS Simulator,id=SIMULATOR_UDID' \
  -derivedDataPath /tmp/yordamchi-build \
  CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- build
bash ios/scripts/check.sh SIMULATOR_UDID \
  /tmp/yordamchi-build/Build/Products/Debug-iphonesimulator/Qori.app
```

Tekshiruv navbat, saqlangan nasihatlar, bildirishnoma tarkibi, vidjet va haqiqiy
app bundle ichidagi Qur’on va shriftlarni, katalog hamda kitobning alohida yuklanishini qamrab oladi. Qurilma testlari
uchun simulyator oldindan ishga tushgan bo‘lishi kerak.

## Komponent o‘lchamlari

O‘lchamlar `Qori/DesignSystem/Palette.swift` ichidagi `AppControl` va `AppRadius` orqali boshqariladi.

| Komponent | Qoida |
| --- | --- |
| Bir satrli forma maydoni | Tashqi qatorga `appInputRow()` qo‘llanadi. Minimal balandlik 44 pt, yon bo‘shliq 16 pt. Qatorga ikkinchi vertikal inset qo‘shilmaydi. |
| Ikonka tugmasi | `appIconTarget()` bosish maydonini kamida 44 × 44 pt qiladi. Ikonka o‘z tabiiy o‘lchamida qoladi. |
| Eni bo‘ylab asosiy tugma | `AppPrimaryButtonStyle` minimal balandlikni 48 pt qilib, shrift, ichki bo‘shliq va bosilgan yoki o‘chirilgan holatlarni belgilaydi. |
| Ilova kartalari va ichki boshqaruvlar | Kartaning burchak radiusi 16 pt, standart ichki boshqaruvniki 12 pt. |
| Ko‘p satrli maydon va qator | Matn va Dynamic Type talab qilganida qator balandlashadi. Tizimning klaviatura, qidiruv, alert va sana tanlash boshqaruvlari tabiiy o‘lchamidan foydalanadi. |

Axborot oynalari va tanlovni darhol saqlaydigan oynalar `SheetCloseAction` orqali yopiladi.
Uning × belgisi VoiceOver’da “Yopish” deb o‘qiladi. Filtr uchun “Qo‘llash”, vaqt yoki sana
tanlovi uchun “Tanlash”, yozuv yoki sozlamani saqlash uchun “Saqlash” ishlatiladi.
Klaviaturani yashiradigan ikonkaning nomi “Klaviaturani yopish”.

## Hisob — telefondagi shaxsiy kundalik

Pastki **Hisob** menyusida kirim/chiqim qo‘shish, tahrirlash, 10 soniya ichida
o‘chirishni qaytarish, oylik hisob, umumiy qoldiq, qidirish, tur/kategoriya/sana
bo‘yicha filtrlar va xarajat kategoriyalari hisoboti mavjud. Maxsus kategoriyalar
Hisob sozlamalari yoki yangi yozuv oynasida qo‘shiladi. Oylik farq kirimdan chiqimni ayirib,
shu oyda qarzdan kirgan va chiqqan pullar ayirmasini qo‘shadi. Qarz va qaytarishlar pul
harakati sanasida hisoblanadi. Umumiy qoldiq boshlang‘ich qoldiq bilan tanlangan davr
oxirigacha bo‘lgan barcha pul harakatlari yig‘indisidir.

UZS summalari tiyin aniqligida butun son sifatida saqlanadi (2 kasr raqamigacha).
Ma’lumotlar Application Support/Hisob/ledger.json ichida atomik yoziladi. Faylni
o‘qishda xato bo‘lsa, u bo‘sh kundalik bilan almashtirilmaydi. Qo‘lda kiritilgan yozuvlar telefonda saqlanadi.

iOS 18 dan boshlab Hisob sozlamalarida **Ovoz orqali hisob qo‘shish**ni yoqing va mikrofonga ruxsat bering.
Kichik, o‘rta yoki katta Hisob vidjetida mikrofon belgisini bosib yozing va qizil stop tugmasi bilan tugating. O‘rta vidjet yozuv vaqtida tovush to‘lqinlarini ko‘rsatadi. Yashil ✓ ni bosib darhol keyingi yozuvni boshlash mumkin. Bir soniyalik saqlash xabaridan keyin mikrofon qaytadi va katta vidjet ro‘yxati yangilanadi.
Katta vidjetdan oxirgi ikkita qoralamani alohida ochish mumkin. Action Button uchun **Hisobga ovozli yozuv** buyrug‘ini tanlang.
Har bir audio o‘zining asl M4A fayli bilan bitta qoralama bo‘ladi. **Avtomatik tahlil** yozuv tugagach audioni server orqali Gemini’ga yuboradi.
**Faqat yozib olish** rejimida audio telefonda qoladi. Hisob → **Qoralamalar** oynasidan yozuvlarni tinglash va keraklilarini tanlab AI tahliliga yuborish mumkin.
Tahlil natijasi ro‘yxatda ko‘rinadi. Bir ovozda aytilgan xarajatlar izohda birga turadi.
Qoralamani ochib summa, kategoriya yoki izohni tahrirlang va tasdiqlang, yoki ro‘yxatda bir nechta tayyor qoralamani tanlab birgalikda tasdiqlang.
Tasdiqlanganda yozuv balansga kiradi. Qoralama tasdiqlanganda yoki o‘chirilganda
uning audio fayli tozalanadi. [Ovoz tahlili xizmatini sozlash](../DEPLOYMENT_QA_SERVER.md#hisob-uchun-gemini-ovoz-tahlili).

Asosiy model/store testi `ios/scripts/check.sh` tarkibida. Simulyatorda UI regressiyasi:

```sh
xcodebuild -project ios/Qori.xcodeproj -scheme HisobChecks \
  -destination 'platform=iOS Simulator,id=SIMULATOR_UDID' \
  CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- test
```

UI testi faqat sinov simulyatorida ishga tushiriladi: vaqtinchalik «UI sinov» yozuvi
orqali qo‘shish, tahrirlash, o‘chirish/qaytarish, tarix va hisobotni tekshiradi.

Hisob summalari faqat to‘liq raqam bilan so‘mda kiritiladi va uch xonadan
bo‘shliq bilan ajratiladi. Yozuv oynasida yoki sozlamada Ming/Million tanlovi
yo‘q. Boshlang‘ich qoldiq ham so‘mda kiritiladi. Manfiy summa uchun oldiga minus qo‘yiladi.
Asosiy kartada ko‘pi bilan ikki kasrli qisqa summa (masalan, ≈ 13,68 mln) va
tagida aniq qiymat (13 675 000 so‘m) birga chiqadi. ≈ faqat yaxlitlash qiymatni
o‘zgartirganda qo‘yiladi. Kundalik, tarix, hisobot va hisobdagi pul to‘liq
raqamda ko‘rsatiladi. Saqlangan qiymatlar o‘zgarmaydi. Kirim yashil, chiqim qizil;
belgilar (+/−) saqlanadi. Yangi yozuvda Saqlash asosiy amal, alohida Tayyor
klaviatura tugmasi yo‘q.

Oy hisobotida xarajat kategoriyalari halqali diagramma bilan ko‘rsatiladi.
Sektorlar tanlangan oy xarajatiga mutanosib; kategoriya ranglari oy o‘zgarganda
saqlanadi va pastdagi summa/foizlar bilan mos keladi. Xarajat bo‘lmasa diagramma
chizilmaydi. Kirim va chiqim farqining sarlavhasi tanlangan davrni ko‘rsatadi.

Kategoriyani Hisob sozlamalarida yoki kategoriya qo‘shish oynasidagi ro‘yxatda
bosib **Asosiy qilish**, **Arxivlash** yoki **O‘chirish** mumkin. Kirim va chiqimning asosiy
kategoriyasi alohida saqlanadi. Ishlatilgan kategoriya arxivlanadi: yangi yozuvda
ko‘rinmaydi, tarix/filtr/hisobotda eski nomi va «Arxivlangan» belgisi bilan qoladi.
Eski yozuvni tahrirlashda uning arxivlangan kategoriyasini saqlash mumkin.
Ishlatilmagan kategoriya o‘chiriladi; «Boshqa» o‘chirilmaydi. Asosiy kategoriya
o‘chirilganda shu turdagi «Boshqa» tanlanadi.

Namoz sahifasi hudud va sanaga mos saqlangan jadvalni internetni kutmasdan
ko‘rsatadi. Kerakli kun mavjud bo‘lsa, bir soatgacha yangi jadval keshdan olinadi.
Keyingi oy oldindan yuklanadi. Birinchi yuklash, hali yuklanmagan hudud yoki davr uchun internet
kerak. Kesh hudud/yil/oy bo‘yicha saqlanadi; eski kesh ham tekshirib o‘qiladi.

Tekshirilgan qisman javob keshlangan oyga sanalar bo‘yicha qo‘shiladi.
Namoz signallari 30 kungacha oldindan rejalashtiriladi. Jadvaldagi kunlar va
iOS ajratgan joyga qarab muddat qisqarishi mumkin. Namoz sahifasida iOS
navbatidagi oxirgi bildirishnoma va uyg‘otuvchi signal sanalari ko‘rinadi.

### Ilova va vidjetning umumiy namoz keshi

Ikkala target `group.uz.namozvaqti.Qori` App Group ruxsatiga ega. Jadval
`Library/Application Support/PrayerSchedules` ichidagi atomik JSON fayllarda
hudud/yil/oy bo‘yicha saqlanadi. To‘liq Hisob yozuvlari va Nasihat kutubxonasi xususiy qoladi; umumiy vidjet uchun faqat ko‘rsatishga kerakli qisqa ma’lumotlar alohida saqlanadi.
Ilova saqlagan jadval vidjet tomonidan ham o‘qiladi. Ilova jadvalni o‘zgartirib
saqlaganda WidgetKit’ga timeline yangilash so‘rovi yuboriladi; ko‘rsatish vaqtini
WidgetKit belgilaydi. O‘zgarmagan ma’lumot va vidjetning o‘z yozuvi qayta yuklash
halqasini hosil qilmaydi.

Eski versiyadan yangilanganda ilovani bir marta oching: kerakli hudud/oyning
UserDefaults keshi tekshirilib umumiy papkaga ko‘chadi. Yangi umumiy jadval mavjud
bo‘lsa, eski xususiy nusxa uni almashtirmaydi. Ilova sahifasi avval keshni ko‘rsatadi,
keyin yangilaydi. Umumiy vidjet jadvalni faqat shu keshdan o‘qiydi, o‘zi internet
so‘rovi yubormaydi. Hali yuklanmagan hudud/oy uchun Namoz sahifasini ochish kerak.

Haqiqiy iPhone uchun ikkala targetning Signing & Capabilities bo‘limida shu App
Group provisioning profilingizda yoqilgan bo‘lishi kerak. Lokal simulyator imzosi
bilan alohida tekshirish:

```sh
bash ios/scripts/check-shared-prayer-cache.sh SIMULATOR_UDID /path/to/Qori.app
```

Bu test app va vidjetning builddan olingan ruxsatlari bilan ikkita alohida jarayonni
imzolaydi: birinchisi jadvalni yozadi, ikkinchisi internet va xususiy keshsiz o‘qiydi.
Sinov uchun noyob hudud kaliti ishlatiladi va sinov fayli o‘chiriladi.


### Mening menyularim va vidjetlar

Har bir asosiy sahifadagi ⚙️ tugmasi ochadigan Sozlamalar ekranida bo‘limlarni
yoqish/o‘chirish, ≡ dan ushlab tartiblash va ☆ tugmasi bilan boshlang‘ich sahifani tanlash mumkin. Tanlangan menyu ★ bilan ko‘rsatiladi.
Dastlab barcha mavjud bo‘limlar yoqilgan, asosiy sahifa Namoz. Kamida bitta bo‘lim qoladi;
asosiy bo‘lim o‘chirilsa, qolganlardan birinchisi tanlanadi. O‘zgarishlar Saqlash
bosilganda qo‘llanadi, Yopish esa menyu o‘zgarishlarini bekor qiladi. Bitta bo‘lim
qolsa tab paneli yashiriladi, sozlamalar tugmasi qoladi.

O‘chirilgan bo‘lim faoliyati to‘xtaydi: Namoz bildirishnomalari va AlarmKit
signallari bekor qilinadi, Nasihat navbati to‘xtaydi, audio/yuklash vazifalari
bekor qilinadi. Ma’lumotlar o‘chirilmaydi. Qayta yoqilganda Nasihatning oldin
ko‘rsatilgan tarixi saqlanadi, keyingi yetkazish kelajak vaqtga rejalashtiriladi.
Eski bildirishnoma yoki vidjet havolasi o‘chirilgan bo‘limni yoqmaydi.

Namoz vidjeti avvalgi `QoriNextPrayer` identifikatorini saqlaydi. Qolgan uchta
vidjet mustaqil identifikatorlarga ega; bo‘limlarni aylantirish tugmalari yo‘q.
O‘chirilgan bo‘limning vidjeti «Bo‘lim o‘chirilgan» deb ko‘rsatadi, uning
ma’lumotlarini o‘qimaydi va havolasi bo‘limni o‘zicha yoqmaydi. Eslatma/nasihat
matnlari privacy-sensitive sifatida belgilangan. Galereya aynan bir xil native
SwiftUI komponentlarini ishlatadi.

Menyu siyosati va ko‘rsatish uchun qisqa nusxalar App Group ichidagi
`Library/Application Support/Dashboard` papkasida atomik JSON sifatida turadi.
Hisob summalari, to‘liq baza, Qur’on kutubxonasi yoki PDFlar bu yerga ko‘chirilmaydi.
Eski moliyaviy snapshotlar keyingi nashrda tozalanadi. Nasihat nusxasi o‘qilmagan
navbatni hamda kamida oxirgi uchta yetkazilgan matnni saqlaydi; kelgusi matnlar
oldingi tarixni siqib chiqarmaydi.

`ios/scripts/check.sh` menyu/navbat, mobil tekshiruvlar, haqiqiy vidjet provider
va alohida jarayonlar orasidagi umumiy holatni tekshiradi. `WidgetUITests` 11 ta
galereya ko‘rinishi va Hisob havolalarini, `MenuUITests` menyu sozlamalari hamda
bosh ekrandagi yoqilgan/o‘chirilgan vidjetni tekshiradi. `render-widgets.sh`
native ko‘rinishlarni PNG fayllariga chiqaradi.

### Ilova ko‘rinishi

Barcha bo‘limlardagi **Sozlamalar → Ko‘rinish** orqali **Tizim**, **Yorug‘** yoki
**Qorong‘i** rejim tanlanadi. Standart tanlov — **Tizim**. Tanlov darhol qo‘llanadi
va ilova qayta ochilganda saqlanadi. PDF sahifalari asl rangida ko‘rsatiladi.

Rang kontrasti: `bash ios/scripts/check-appearance.sh SIMULATOR_UDID`.
`HisobChecks` sxemasidagi `AppearanceUITests` rejim almashishi, haqiqiy ekran
ranglari va qayta ochilganda saqlanishini tekshiradi.
