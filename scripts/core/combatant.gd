## 战斗中的一个单位：玩家或敌人。只存状态，不管界面。
extends RefCounted

var name: String
var max_hp: int
var hp: int
var block := 0
var burn := 0       # 燃烧：回合结束时受到等量伤害（无视格挡），然后减 1
var mark := 0       # 标记：下一次受到的伤害 +mark，然后清零
var strength := 0   # 力量：每次攻击额外加这么多伤害（玩家：每段伤害 +X）
var thorns := 0     # 反刺：每被命中一次，对攻击者造成这么多伤害
var enraged := false

# 敌人专用
var id := ""
var intents: Array = []
var intent_index := 0
var passives: Dictionary = {}


func _init(p_name := "", p_hp := 1) -> void:
	name = p_name
	max_hp = p_hp
	hp = p_hp


func copy() -> RefCounted:
	var c = get_script().new(name, max_hp)
	c.hp = hp
	c.block = block
	c.burn = burn
	c.mark = mark
	c.strength = strength
	c.thorns = thorns
	c.enraged = enraged
	c.id = id
	c.intents = intents
	c.intent_index = intent_index
	c.passives = passives
	return c


func is_alive() -> bool:
	return hp > 0


## 受到伤害，先扣格挡再扣血。返回实际扣掉的血量。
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


## 这个敌人本回合会造成的总伤害（给界面和 AI 用）
func incoming_damage() -> int:
	var it := current_intent()
	if it.get("type", "") != "attack":
		return 0
	return (int(it.value) + strength) * int(it.get("times", 1))


func intent_text() -> String:
	var it := current_intent()
	var extra := ""
	if int(it.get("block", 0)) > 0:
		extra = " + 防御 %d" % int(it.block)
	match it.get("type", ""):
		"attack":
			var times: int = int(it.get("times", 1))
			var dmg: int = int(it.value) + strength
			return ("攻击 %d" % dmg if times == 1 else "攻击 %d×%d" % [dmg, times]) + extra
		"block":
			return "防御 %d" % int(it.value)
		"buff":
			return "强化 力量+%d" % int(it.value) + extra
		"curse":
			return "塞 %d 张诅咒" % int(it.value) + extra
	return "？"


func passive_text() -> String:
	var parts: Array = []
	for k in passives.keys():
		var v = passives[k]
		match k:
			"thorns": parts.append("反伤 %d" % v)
			"cleanse": parts.append("净化")
			"load_drain": parts.append("吸负荷 %d" % v)
			"seal": parts.append("封印")
			"resonance": parts.append("共鸣 %d" % v)
			"backlash_feed": parts.append("吞反噬 %d" % v)
			"enrage": parts.append("狂暴 %d" % v if not enraged else "已狂暴")
	return "  ".join(parts)


## 被动的完整说明（鼠标悬停在敌人上时显示）
func passive_help() -> String:
	var parts: Array = []
	for k in passives.keys():
		var v = passives[k]
		match k:
			"thorns": parts.append("反伤 %d：你每打中它一次，你受到 %d 伤害（格挡能挡）。" % [v, v])
			"cleanse": parts.append("净化：它每次行动后，清掉自己身上的燃烧和标记。")
			"load_drain": parts.append("吸负荷 %d：你每回合开始时，负荷 +%d。" % [v, v])
			"seal": parts.append("封印：你每回合开始时，随机一张手牌本回合不能打出。")
			"resonance": parts.append("共鸣 %d：同伴被击败时，它力量 +%d、格挡 +10。同伴最好一起压低血量再一起打死。" % [v, v])
			"backlash_feed": parts.append("吞反噬 %d：你每次负荷溢出（反噬），它格挡 +%d。" % [v, v])
			"enrage": parts.append("狂暴 %d：生命第一次降到一半以下时，力量 +%d。" % [v, v] if not enraged else "已狂暴：力量已经提高了。")
	return "\n".join(parts)
