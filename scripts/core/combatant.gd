## 战斗中的一个单位：玩家或敌人。只存状态，不管界面。
extends RefCounted

var name: String
var max_hp: int
var hp: int
var block := 0
var burn := 0       # 点燃层数：回合结束时受到等量伤害，然后减 1
var strength := 0   # 力量：每次攻击额外加这么多伤害

# 敌人专用：行动模式按顺序循环
var intents: Array = []
var intent_index := 0


func _init(p_name := "", p_hp := 1) -> void:
	name = p_name
	max_hp = p_hp
	hp = p_hp


func is_alive() -> bool:
	return hp > 0


## 受到伤害，先扣护甲再扣血。返回实际扣掉的血量。
func take_damage(amount: int) -> int:
	var absorbed: int = min(block, amount)
	block -= absorbed
	var lost: int = min(hp, amount - absorbed)
	hp -= lost
	return lost


func current_intent() -> Dictionary:
	if intents.is_empty():
		return {}
	return intents[intent_index % intents.size()]


func intent_text() -> String:
	var it := current_intent()
	match it.get("type", ""):
		"attack":
			var times: int = it.get("times", 1)
			var dmg: int = it.value + strength
			return "攻击 %d" % dmg if times == 1 else "攻击 %d×%d" % [dmg, times]
		"block":
			return "防御 %d" % it.value
		"buff":
			return "强化 力量+%d" % it.value
	return "？"
