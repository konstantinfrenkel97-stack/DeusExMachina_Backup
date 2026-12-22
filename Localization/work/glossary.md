# Глоссарий перевода (рабочий)

Решения владельца: литературный перевод; испанский нейтральный (без vosotros); Лена богам usted
(кроме Тора — tú), боги ей tú; tsarevna / zarevna; Realm of Fantasy / el Reino de la Fantasía;
Koschei the Deathless / Koschéi el Inmortal; Baron Samedi / el Barón Samedi; грубость как в оригинале;
«тот самый» у Лены (Осирис) = Яхве. Одобренный образец: approved_sample.txt.

| Русский | EN | ES |
|---|---|---|
| Миф (книга) | Myth | Mito |
| Лена | Lena | Lena |
| величие | Majesty | majestad |
| фантазия (ресурс) | Fantasy | fantasía |
| эссенция | essence | esencia |
| страница | page | página |
| атака / урон | Attack / damage | ataque / daño |
| броня | Armor | armadura |
| точность | Accuracy | precisión |
| уклонение | Evasion | evasión |
| удача | Luck | suerte |
| инициатива | Initiative | iniciativa |
| здоровье, HP | health, HP | salud, PS |
| бафф / дебафф | buff / debuff | mejora / penalización |
| стойка | stance | postura |
| метка / марка | mark | marca |
| оглушение | stun | aturdimiento |
| периодический урон | damage over time | daño periódico |
| чистый урон | true damage | daño puro |
| ход / раунд | turn / round | turno / ronda |
| ульта | ultimate | habilidad definitiva |
| пассивка | passive | pasiva |
| храм (хаб) | Temple | Templo |
| Сотворение | Creation | Creación |

## Локации
Хельхейм Helheim/Helheim · Ад Hell/el Infierno · Тоннели the Tunnels/los Túneles · Облака the Clouds/las Nubes ·
Звёзды the Stars/las Estrellas · Горы the Mountains/las Montañas · Арена the Arena/la Arena · Замок the Castle/el Castillo ·
Пустыня the Desert/el Desierto · Глубина the Depths/las Profundidades · Острова the Islands/las Islas ·
Корабли the Ships/los Barcos · Джунгли the Jungle/la Jungla · Сад the Garden/el Jardín · Топь the Marsh/la Ciénaga

## Боги
Чернобог Chernobog/Chernobog · Дану Danu · Аид Hades/Hades · Кощей Koschei/Koschéi · Локи Loki · Моргана (Лефей) Morgan (le Fay)/Morgana (le Fay) ·
Один Odin/Odín · Осирис Osiris/Osiris · Посейдон Poseidon/Poseidón · Самди Samedi · Сет Set · Шива Shiva/Shiva ·
Сусаноо Susanoo · Тор Thor/Thor · Зевс Zeus/Zeus

## Эссенции
Хаос Chaos/Caos · Смерть Death/Muerte · Природа Nature/Naturaleza · Власть Power/Poder · Сила Strength/Fuerza

## Испанский: правила
- Нейтральный: «ustedes» вместо vosotros (и в репликах персонажей тоже: «¡Atrapen!», не «¡Atrapad!»).
- Без сленга одной страны: не «tío, coño, capullo, flipar, pillar, chaval, vale, guay» (Испания) и не «che, güey, pibe, chamba» (Латам).
  Грубость передаём общепонятным: imbécil, idiota, mierda, maldito, ¡qué diablos!, joder — нельзя; «carajo» — только Латам, тоже не надо.
- Кавычки в репликах: «…» (как в EN "…").

## Комнаты замка и ресурсы кампании
Сад творения Garden of Creation / el Jardín de la Creación · Весы переосмысления Scales of Reconsideration / la Balanza de la Reconsideración
(«Додумать» Think Further / Profundizar; «Передумать» Reconsider / Reconsiderar) · Бесконечная библиотека Infinite Library / la Biblioteca Infinita ·
Колодец памяти Well of Memory / el Pozo de la Memoria («Забыть боль» Forget the Pain / Olvidar el dolor; «Вспомнить прошлое» Remember the Past / Recordar el pasado) ·
забвение oblivion / olvido · мысли Thoughts / pensamientos · артефакт artifact / artefacto · оружие / броня / безделушка weapon / armor / trinket — arma / armadura / baratija

## Подстановки и формы множественного числа (для переводчиков)
Строки с числами переводятся шаблоном, а не готовым текстом (их обрабатывает `Tr.f`, Localization/tr.gd):
- `%d`, `%s` — подставляемое число / текст. Их количество и типы в переводе должны совпадать с оригиналом.
- `{форма|форма|…}` — формы слова для ближайшего числа слева. Русский пишет три формы (1 ход, 2 хода, 5 ходов),
  английский и испанский — две: `на %d {ход|хода|ходов}` → `for %d {turn|turns}` / `durante %d {turno|turnos}`.
  Группа всегда относится к числу СЛЕВА от неё — ставить её перед числом нельзя.
- `%2$s`, `%1$d` — подстановка по номеру аргумента (с 1), если в переводе порядок слов другой.
- Пример с Весов: `Купить эссенцию\n%d {мысль|мысли|мыслей}` → `Buy essence\n%d {thought|thoughts}`.
