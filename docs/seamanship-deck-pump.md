# Ручна трюмна помпа: палубна вахта

Відійдіть від штурвала клавішею **E** (на геймпаді **B + A**). Пройдіть лівим бортом до передньої частини кормової рубки. Станьте біля руків’я помпи й подивіться на нього. Коли з’явиться підказка, **E / B + A** починає відкачування; повторне натискання зупиняє. Помпа не зашиває пробоїну. Спроба йти, зміна камери, пауза або втрата фокуса відпускає руків’я. Після повернення до гри вахту треба почати знову.

Підказка прив’язана до помпи в тривимірній сцені, з перевіркою глибини; поза досяжністю або з вимкненими приладами вона не показується. На відкритій воді насос не запускається дистанційно зі штурвала. Вода, крен та перенесення початку координат не змінюють положення помпи відносно палуби.

## Integration contract

The camera consumes an optional hull-local standing point and hint point from the ship and the existing deck-interact command from the main scene. It takes a grip only in captured deck view within 0.43 m of the operator stance, with the grip ahead and within the sailor’s gaze. The static hull walk bake stays untouched: the supplied swept fitting keep-out rectangle supplements axis-sliding collision only on ships with that fitting. Walking without a pump retains its original collision map.

The camera sets only the work flag. It never edits water volume, structural state, rig pose or vessel motion. Fixed-step pumping and lever movement belong to their separate modules. An old ship/damage model without the capability simply keeps its ordinary deck and helm interaction.

## QA

Run `godot --headless --path . --script res://tools/qa/seamanship_pump_deck.gd -- --qa`. The test opens the normal main scene, routes the walker from the helm to the installed station, checks bow access and lever clearance, and sends ordinary E and B+A events. It checks focus, pause, manual release, missing capture, departure, camera change, HUD hiding and floating-origin continuity. A small prefilled bilge is a controlled fixture for pumping, not a claim that an intact ship leaks. Without the two complementary modules, the same test exercises an explicitly labeled test fitting and model. Headless checks do not certify on-screen appearance, human comfort or hardware FPS.
