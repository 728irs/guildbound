class_name InventoryState
extends RefCounted
## Phase 20: the party's shared storage -- same "no splitting" spirit as
## PartyState.gold/crafter_ranks/known_legendary_recipes (one party, not
## one inventory per member). Built to actually hold the monster-drop
## materials DESIGN.md's Crafting section already calls for ("no mining/
## gathering... core crafting materials come from monster drops
## instead"), now that there's somewhere for a drop to go besides an
## instant auto-equip.
##
## Two containers: a carried "bag" (limited capacity, upgradeable via
## quest reward or purchase -- see PartyState.turn_in_quest()/
## upgrade_bag()) and a "bank" (no carried-capacity pressure, organized
## into player-named tabs instead, same spirit as a real MMO bank). Both
## store the same shape: stack id (an items.json item_id or a
## materials.json material_id -- see GameDB.is_stack_id()) -> quantity.
##
## "Capacity" here means *distinct stack count*, not a fixed grid
## position -- there's no inventory/bank UI yet to grid-position against
## (same "mechanics before UI" order as QuestState before a quest log),
## and distinct-stack-count is the simplest rule that still makes a bag
## upgrade a real, testable lever: once a stack already exists, adding
## more of it never needs a new slot, only a genuinely new stack id does.
## Equipment items have no per-instance uniqueness yet (no rolled bonus
## attributes implemented -- see rarities.json's own note), so two drops
## of the same item_id are indistinguishable and stacking them is
## perfectly correct, not a simplification that loses data.

const BAG_BASE_CAPACITY := 24
## No upgrade lever on a bank tab -- more bank room today means another
## tab (create_bank_tab()), not a bigger one. Generous since a tab is
## meant to hold "all your caster gear" or similar, not be a pressure
## point like the carried bag is.
const BANK_TAB_CAPACITY := 60

var bag: Dictionary = {}        # stack id -> count
var bag_capacity: int = BAG_BASE_CAPACITY
## [{"name": String, "items": Dictionary (stack id -> count)}, ...] --
## always at least one tab; players can add more (create_bank_tab()) to
## organize by however they see fit (e.g. one tab per class's gear).
var bank_tabs: Array = []


func _init() -> void:
	bank_tabs.append({"name": "General", "items": {}})


func bag_count(id: String) -> int:
	return int(bag.get(id, 0))


func bag_distinct_count() -> int:
	return bag.size()


## Adds `count` of `id` to the bag. A brand-new stack is rejected outright
## (no partial add) if the bag is already at its distinct-stack capacity;
## adding to an already-present stack always succeeds, since quantity
## itself is never capped, only how many different things you carry.
func add_to_bag(id: String, count: int = 1) -> bool:
	assert(count > 0, "add_to_bag: count must be positive")
	if not bag.has(id) and bag.size() >= bag_capacity:
		return false
	bag[id] = bag_count(id) + count
	return true


## Removes up to `count` of `id`; returns false (no change at all) if the
## bag doesn't actually have that many -- no partial removal.
func remove_from_bag(id: String, count: int = 1) -> bool:
	if bag_count(id) < count:
		return false
	var remaining := bag_count(id) - count
	if remaining <= 0:
		bag.erase(id)
	else:
		bag[id] = remaining
	return true


## "Upgrade your bag size over time through quest rewards or through
## purchasing upgrades" -- both just call this; it doesn't care which
## (see PartyState.turn_in_quest()'s "bag_slots" reward and
## PartyState.purchase_bag_upgrade()).
func upgrade_bag_capacity(extra_slots: int) -> void:
	assert(extra_slots > 0, "upgrade_bag_capacity: extra_slots must be positive")
	bag_capacity += extra_slots


func bank_tab_names() -> Array[String]:
	var names: Array[String] = []
	for tab in bank_tabs:
		names.append(String(tab["name"]))
	return names


func create_bank_tab(name: String) -> void:
	bank_tabs.append({"name": name, "items": {}})


func rename_bank_tab(tab_index: int, name: String) -> bool:
	if tab_index < 0 or tab_index >= bank_tabs.size():
		return false
	bank_tabs[tab_index]["name"] = name
	return true


func bank_tab_count(tab_index: int, id: String) -> int:
	if tab_index < 0 or tab_index >= bank_tabs.size():
		return 0
	return int(bank_tabs[tab_index]["items"].get(id, 0))


## Moves `count` of `id` from the carried bag into bank tab `tab_index` --
## same distinct-stack capacity rule as the bag (BANK_TAB_CAPACITY), and
## the whole move is all-or-nothing: a tab-capacity or bag-shortfall
## failure leaves both sides untouched.
func deposit(tab_index: int, id: String, count: int = 1) -> bool:
	if tab_index < 0 or tab_index >= bank_tabs.size():
		return false
	var items: Dictionary = bank_tabs[tab_index]["items"]
	if not items.has(id) and items.size() >= BANK_TAB_CAPACITY:
		return false
	if not remove_from_bag(id, count):
		return false
	items[id] = int(items.get(id, 0)) + count
	return true


## The reverse of deposit() -- fails (no change either side) if the tab
## doesn't have enough, or if the bag has no room for a brand-new stack.
func withdraw(tab_index: int, id: String, count: int = 1) -> bool:
	if tab_index < 0 or tab_index >= bank_tabs.size():
		return false
	var items: Dictionary = bank_tabs[tab_index]["items"]
	if int(items.get(id, 0)) < count:
		return false
	if not add_to_bag(id, count):
		return false
	var remaining := int(items[id]) - count
	if remaining <= 0:
		items.erase(id)
	else:
		items[id] = remaining
	return true


func to_save_dict() -> Dictionary:
	return {
		"bag": bag,
		"bag_capacity": bag_capacity,
		"bank_tabs": bank_tabs,
	}


static func from_save_dict(d: Dictionary) -> InventoryState:
	var inv := InventoryState.new()
	inv.bag = d.get("bag", {})
	inv.bag_capacity = int(d.get("bag_capacity", BAG_BASE_CAPACITY))
	if d.has("bank_tabs") and not (d["bank_tabs"] as Array).is_empty():
		inv.bank_tabs = d["bank_tabs"]
	return inv
