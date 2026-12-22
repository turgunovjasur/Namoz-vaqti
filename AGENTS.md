# Loyiha qoidalari

Kod yozish yoki fayllarni o‘zgartirish uchun foydalanuvchi aynan shu ishni aniq buyurishi kerak. Savol, tahlil, dizayn muhokamasi yoki maketga bildirilgan fikrga javob berish bilan cheklan. Avvalgi topshiriq uchun berilgan ruxsatni keyingi o‘zgarishga tatbiq etma.

## Git branchlari, testlar va telefonga o‘rnatish

1. Har safar ish boshlashdan oldin `dev` branchiga o‘t (`git switch dev`) va `main`dan pull ol (`git pull origin main`).
2. Barcha kod o‘zgarishlarini faqat `dev` branchida qil.
3. O‘zgarishlarni `dev` branchida test qil.
4. O‘zgarishlarni faqat testlar muvaffaqiyatli o‘tgandan keyin `dev`dan `main`ga qo‘sh.
5. Telefonga faqat `main` branchidan yig‘ilgan ilovani o‘rnat.
