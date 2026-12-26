# Палубна вахта

**E** (на геймпаді: утримуй **B** і натисни **A**) ставить тебе на палубу. Із зовнішнього ракурсу ти почнеш за штурвалом. Із носового ракурсу залишишся на носі. **WASD / лівий стік** — ходити відносно погляду, **миша без затиснутої кнопки / правий стік** — огляд. Шхуна продовжує йти під вітрилами; крок убік не повертає кермо, крок назад не прибирає вітрила. Пройди до штурвала й знову натисни **E / B+A**, щоб узяти керування. **C / Y** зберігає знайомий перемикач камер, **Esc / Start** звільняє курсор на паузі. Після перемикання вікон клацни у грі, щоб повернути огляд. **H / X** прибирає підказки. На палубі натискання коліщатка / **A** зберігає вирівнювання горизонту.

Коли діє модель пошкодження, прилади показують стан вітрил, керма та корпусу тільки після помітного пошкодження. Якщо треба повторити вправу, на паузі є окрема дія «Тренування: відновити пошкоджене судно». Це явне скидання симуляції пошкоджень, не ремонт у морі. У справного судна цей пункт відсутній. Після відновлення фокус повертається до безпечного пункту зміни ракурсу, а не виходу з гри.

## Геометрія і межі

- Camera eyes stand 1.69 m above the actual finished planks at rest. The soles stay in ship-local metres through pitch, heel, heave and floating-origin shifts. A live spar makes the observer duck, with no invented head bob.
- The static 5 cm grid is baked offline from the shipped hull and fittings, foredeck, carvings and lamp meshes. Closed cells block the hull edge, rails, masts, skylights, coachroofs, helm and fittings. Squeezing sideways and stepping over low gear is deliberately slower. There is no jumping, climbing, below-deck interior, overboard swimming, independently simulated character mesh, rope-grabbing or full-body animation.
- Ship-local planar collision and two boom clearance checks replace a second physics world. No extra render passes, lights or materials are added. Eyes follow the real deck while the existing optional horizon comfort stabilizes gaze separately.
- The grid is generated data, not a rectangular proxy. After changing static fittings, regenerate and run the repeatability check:

```sh
godot --headless --audio-driver Dummy --path . --script res://tools/qa/bake_deck_walk.gd -- --write-deck-grid
godot --headless --audio-driver Dummy --path . --script res://tools/qa/bake_deck_walk.gd
godot --headless --audio-driver Dummy --path . --script res://tools/qa/deck_watch.gd -- --qa
```

The headless scene test exercises real key/pad events, passage width, body sliding, plank heights, pause/focus and floating origins. It does not validate native mouse capture, frame rate, or how the view feels on real hardware.
