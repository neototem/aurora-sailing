# Огляд трюму з палуби

Від штурвала натисніть **E** (на геймпаді, утримуючи **B**, натисніть **A**). Пройдіть правим проходом уперед. Люк розташований посеред палуби трохи попереду грот-щогли. Зупиніться праворуч від нього й опустіть погляд на латунну застібку. Той самий **E / B+A** відкриває або закриває кришку. Якщо підказки вимкнені через **H**, застібка все одно працює.

Щоб оглянути трюм, подивіться вниз і всередину відкритого люка. Моряк трохи нахилиться, не зрушуючи ніг. Миша й правий стік мають однакову можливість опустити погляд. У трюм не можна провалитися або спуститися. Якщо відійти або змінити камеру, кришка залишиться в попередньому положенні. **F5** зберігає стан судна; після **F9** люк буде закритим, а збережена кількість води відновиться.

## Developer checks (official Godot 4.7.2)

From the project root:

    godot --headless --audio-driver Dummy --script res://tools/qa/hold_inspection_station.gd -- --require-hatch

Run this gate on the joined model and interaction branches. The test refuses to pass without the genuine fitted ship and moving lid. It walks from the wheel using actual SDL stick events, uses captured mouse and right-stick look, sends physical E / B+A, H, chart, pause and F5/F9 commands, and checks the existing wheel, pump, mat and sheet are not ambiguous. It drives into the swept-lid footprint, checks planted soles, and traces sightlines from the actual standing camera through the fitted geometry. No frustum ray by itself is a rendered picture or a native performance measurement.

On the older source ship, running without flags checks there is no phantom hint, interaction or barrier. The explicit optional `--contract-double` fixture exercises input without verifying any hatch geometry; never use its result as the integration gate.

The optional ship contract returns a ship-local stance, fixed fastening, and permanently protected footprint. The ship owns the commanded lid state, its motion and F9 securing; the station never sets the flood volume, moves the player's feet or creates another camera. The fixture, tests and hint use no new global action names or save fields.
