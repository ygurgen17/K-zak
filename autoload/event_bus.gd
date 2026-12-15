extends Node
## Sistemler arası haberleşme. Sistemler birbirini doğrudan tanımak yerine
## bu sinyaller üzerinden konuşur; böylece modüller bağımsız kalır.

signal player_damaged(amount: float, source: String)
signal player_crashed(source: String)
signal player_landed(impact: float)
signal trick_landed(trick_name: String)
signal player_died
signal run_finished(time_seconds: float)
