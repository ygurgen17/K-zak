extends Node
## Sistemler arası haberleşme. Sistemler birbirini doğrudan tanımak yerine
## bu sinyaller üzerinden konuşur; böylece modüller bağımsız kalır.

signal player_damaged(amount: float, source: String)
signal player_crashed(source: String)
signal player_landed(impact: float)
signal trick_landed(trick_name: String)
signal player_died
signal run_finished(time_seconds: float)
signal item_picked(item_id: String, amount: int)
signal message(text: String)
signal fire_lit(position: Vector3)
signal gold_picked(amount: int)
signal purchased(id: String)
signal jump_rewarded(gold: int, height: float, trick: String)
signal animal_killed(kind_name: String, gold: int)
signal hint(id: String, text: String)
signal checkpoint_reached(index: int)
signal level_up(level: int)
signal buff_picked(kind: String)
