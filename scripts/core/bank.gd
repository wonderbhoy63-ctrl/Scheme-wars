class_name Bank
extends RefCounted
## Brassic Bank: Mick's account. Cash in hand (Game.cash) is what you carry and
## can lose; the account (Game.bank) is safe. Phone payments (cabs, food) come
## out of the account first, then cash.


static func total() -> float:
	return float(Game.cash) + Game.bank


static func log_it(text: String, amount: float) -> void:
	Game.bank_log.push_front({"t": Game.clock_text(), "text": text, "amount": amount})
	if Game.bank_log.size() > 40:
		Game.bank_log.resize(40)


## Pay from the account, then cash. Returns false if you can't afford it.
static func pay(amount: float, what: String) -> bool:
	if total() + 0.001 < amount:
		return false
	var from_bank := minf(Game.bank, amount)
	Game.bank -= from_bank
	var rest := amount - from_bank
	if rest > 0.0:
		Game.add_cash(-int(ceil(rest)))
	log_it(what, -amount)
	return true


static func deposit(amount: int) -> void:
	amount = mini(amount, Game.cash)
	if amount <= 0:
		return
	Game.add_cash(-amount)
	Game.bank += amount
	log_it("Cash paid in", amount)


static func withdraw(amount: int) -> bool:
	if Game.bank < amount:
		return false
	Game.bank -= amount
	Game.add_cash(amount)
	log_it("Cash machine", -amount)
	return true


static func receive(amount: float, what: String) -> void:
	Game.bank += amount
	log_it(what, amount)
