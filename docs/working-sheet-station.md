# Шкоти з палуби

Залиште штурвал клавішею **E** (на геймпаді **B+A**). Ступіть праворуч і подивіться вниз на лебідку біля правого борту: до неї приходить шкот від нижнього блока позаду штурвала. Коли з’явиться підказка, ще раз натисніть **E / B+A**, щоб узяти шкот.

- **J / B+↑** добирає, **K / B+↓** травить. Можна підняти погляд і стежити за вітрилом. Поодиноке натискання **E / B+A** відпускає шкот, не скидаючи налаштування. **V / L3** перемикає ручне й автоматичне налаштування, як раніше.
- Хода відразу звільняє руки. Пауза, карта, втрата фокуса, зміна огляду й завантаження також припиняють роботу. Стоячи далеко від снасті, не можна керувати шкотами через **J/K**. Початкове керування за штурвалом не змінилося.
- Це доступ до **спільного обмеження розкриття гафельних вітрил**, а не два незалежні шкоти. Коли ви травите, вітер відкриває гік, лише якщо цього дозволяє курс. Це не анімація рук, симуляція тертя лебідки чи привід, що повертає гік на заданий кут.

## Validation

Run `godot --headless --path . --audio-driver Dummy --script res://tools/qa/working_sheet_station.gd -- --qa`. Uses a disposable test voyage file and the actual scene, fixed-step loop, captured mouse, physical keyboard and SDL input events.

- The line target is the existing endpoint of the starboard main tackle, at ship-local (1.408, 2.661, 8.711) m. From the normal helm we walked to (0.967, 8.700) m in XZ using the D key. The measured working distance was **0.441 m**; helm interaction does not overlap.
- Two branches of the same saved voyage: hold heading and the same wind, haul or ease for 4.5 simulated seconds, then release the buttons and let the existing rig settle for 12 seconds. On official Godot 4.7.2 Linux headless, hauled: 3° limit, 3.00° main boom, modeled cloth load 1.000; eased: 85° limit, 73.07° main boom, modeled load 0.006. The fore boom followed the existing rig's proportion in both cases. These are controlled outputs of the game's model, not empirical schooner measurements or optimal sail settings.
- Covers assist/manual transfer, no remote steering or deck trim, range, release on the first walking input, gauge/H, no reflection-layer hint, F5/F9, kilometre rebase, chart, focus, pause, camera switch, and the same line-rate response at 30 and 120 render updates/s. These update rates are **test inputs**, not measured FPS. Physical controller feel, visual legibility on a GPU and native platform performance require a playtest.
