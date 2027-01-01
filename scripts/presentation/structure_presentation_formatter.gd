class_name StructurePresentationFormatter
extends RefCounted
## Pure Korean strings for the building HUD and server results.

const REASONS: Dictionary[String, String] = {
	"bad_type": "요청 형식이 올바르지 않습니다",
	"bad_sequence": "요청 순서가 올바르지 않습니다",
	"bad_definition_id": "구조물 종류가 올바르지 않습니다",
	"bad_structure_id": "구조물 ID가 올바르지 않습니다",
	"bad_item_id": "자재 ID가 올바르지 않습니다",
	"bad_quantity": "자재 수량이 올바르지 않습니다",
	"not_joined": "아직 월드에 접속하지 않았습니다",
	"rate_limited": "요청이 너무 잦습니다",
	"unknown_structure_definition": "알 수 없는 구조물 종류입니다",
	"not_player_buildable": "직접 지을 수 없는 구조물입니다",
	"bad_rotation": "회전값이 올바르지 않습니다",
	"out_of_bounds": "맵 바깥에는 지을 수 없습니다",
	"too_far": "너무 멉니다",
	"cell_not_loaded": "아직 불러오지 않은 지역입니다",
	"slot_occupied": "이미 다른 구조물이 차지한 자리입니다",
	"blocked_by_entity": "사람이나 좀비가 자리를 막고 있습니다",
	"blocked_by_terrain": "물이나 나무가 있는 자리에는 지을 수 없습니다",
	"structure_limit": "이 지역의 구조물 한도에 도달했습니다",
	"structure_id_failed": "구조물 ID를 만들지 못했습니다",
	"unknown_structure": "이미 없거나 알 수 없는 구조물입니다",
	"not_owner": "배치한 사람만 취소하거나 철거할 수 있습니다",
	"not_a_door": "문이 아닙니다",
	"structure_not_usable": "지금 사용할 수 없는 구조물입니다",
	"door_already_in_state": "문이 이미 그 상태입니다",
	"building_unavailable": "건축 시스템을 사용할 수 없습니다",
	"structure_not_under_construction": "짓는 중이거나 손상된 구조물이 아닙니다",
	"structure_under_construction": "짓는 중에는 철거할 수 없습니다",
	"materials_complete": "필요한 자재가 이미 모두 들어갔습니다",
	"material_not_needed": "그 자재는 필요하지 않습니다",
	"no_materials_carried": "넣을 수 있는 자재를 들고 있지 않습니다",
	"item_not_in_inventory": "그 자재를 들고 있지 않습니다",
	"unknown_inventory": "소지품을 찾을 수 없습니다",
	"nothing_to_move": "옮길 자재가 없습니다",
	"bad_offer": "자재 목록 형식이 올바르지 않습니다",
	"duplicate_item": "같은 자재 묶음이 중복됐습니다",
	"unknown_item": "알 수 없는 자재입니다",
	"materials_missing": "자재가 부족해 작업할 수 없습니다",
	"already_working": "이미 작업 중입니다",
	"not_working": "현재 작업 중이 아닙니다",
	"too_many_workers": "이 구조물의 작업자가 너무 많습니다",
	"refund_failed": "자재를 돌려놓지 못했습니다",
	"fire_full": "장작이 가득 찼습니다",
	"fire_out": "모닥불이 꺼져 있습니다. 장작을 넣어 주세요",
	"nothing_to_cook": "구울 재료를 들고 있지 않습니다",
	"seeds_missing": "심을 씨앗을 들고 있지 않습니다",
	"water_missing": "줄 물을 들고 있지 않습니다",
	"soil_wet": "흙이 이미 충분히 젖어 있습니다",
	"barrel_empty": "빗물통이 비어 있습니다",
	"inventory_full": "소지품이 가득 찼습니다",
	"already_crafting": "하던 일을 먼저 끝내세요",
	"busy": "하던 일을 먼저 끝내세요",
	"player_prone": "엎드린 채로는 할 수 없습니다",
	"container_not_empty": "보관 상자 안에 물건이 남아 있습니다",
	"player_dead": "사망한 상태에서는 할 수 없습니다",
	"player_resting": "쉬는 중에는 할 수 없습니다",
	"not_online": "플레이어가 월드에 없습니다",
}


static func result_text(ok: bool, reason: String) -> String:
	if ok:
		return "건축 요청 승인"
	return "건축 요청 거부: %s" % REASONS.get(reason, reason if not reason.is_empty() else "알 수 없는 사유")


## The answer to tending a garden; what an accepted one did shows by itself.
static func tend_result_text(ok: bool, reason: String) -> String:
	return "" if ok else REASONS.get(reason, reason)


static func work_stop_text(reason: String) -> String:
	var labels: Dictionary[String, String] = {
		"stopped": "작업을 멈췄습니다", "switched": "다른 구조물로 작업을 옮겼습니다",
		"work_finished": "작업이 끝났습니다", "structure_removed": "구조물이 없어져 작업을 멈췄습니다",
		"structure_unloaded": "구조물이 보이는 범위에서 벗어났습니다",
		"cooking_finished": "재료를 모두 구웠습니다", "fire_out": "모닥불이 꺼져 굽기를 멈췄습니다",
	}
	return labels.get(reason, REASONS.get(reason, reason))


static func material_text(required: Dictionary, delivered: Dictionary, items: ItemCatalog) -> String:
	var parts: PackedStringArray = []
	var ids: PackedStringArray = PackedStringArray(required.keys())
	ids.sort()
	for item_id: String in ids:
		var definition: ItemDefinition = items.get_definition(item_id) if items != null else null
		var development_names: Dictionary[String, String] = {"dev_wood": "목재", "dev_nails": "못"}
		var name: String = development_names.get(item_id, definition.display_name if definition != null else item_id)
		parts.append("%s %d/%d" % [name, int(delivered.get(item_id, 0)), int(required[item_id])])
	return " · ".join(parts) if not parts.is_empty() else "자재 없음"


static func structure_summary(entry: Dictionary, worker_count: int, items: ItemCatalog) -> String:
	if entry.is_empty():
		return "대상 구조물: 없음"
	var state: String = str(entry.get(ClientStructureState.KEY_STATE, ""))
	var progress: int = roundi(float(entry.get(ClientStructureState.KEY_PROGRESS, 0.0)) * 100.0)
	var materials: String = material_text(entry.get(ClientStructureState.KEY_REQUIRED, {}), entry.get(ClientStructureState.KEY_DELIVERED, {}), items)
	return "대상: %s | %s | %d%% | 작업자 %d명" % [state_label(state), materials, progress, worker_count]


## The line of a piece that was damaged: what is left of it and what mending takes.
static func damage_summary(health_fraction: float, costs: Dictionary, worker_count: int, items: ItemCatalog) -> String:
	return "대상: %s | 수리: %s | 작업자 %d명" % [damage_label(health_fraction), material_text(costs, {}, items), worker_count]


## What is left of a damaged piece, never 0 or 100 %.
static func damage_label(health_fraction: float) -> String:
	return "손상 · 내구도 %d%%" % clampi(roundi(health_fraction * 100.0), 1, 99)


## The line of a finished campfire: how much wood burns, who cooks.
static func fire_summary(fuel: int, capacity: int, cook_count: int) -> String:
	return "대상: 모닥불 | %s %d/%d | 굽는 사람 %d명" % ["장작" if fuel > 0 else "꺼짐 · 장작", fuel, capacity, cook_count]


## The line of a garden bed or a rain barrel.
static func garden_summary(entry: Dictionary, definition: StructureDefinition, crops: CropCatalog) -> String:
	var water: String = "물 %d/%d" % [int(entry[ClientStructureState.KEY_WATER]), definition.water_capacity]
	var crop_id: String = str(entry[ClientStructureState.KEY_CROP])
	if not definition.grows_crops or crop_id.is_empty():
		return "%s: %s" % [definition.display_name, water if not definition.grows_crops else "비어 있음"]
	var crop: CropDefinition = crops.get_crop(crop_id)
	var growth: int = entry[ClientStructureState.KEY_GROWTH]
	var text: String = "%s: %s" % [definition.display_name, crop.display_name if crop != null else crop_id]
	if growth >= FarmRules.RIPE_PERCENT:
		return text + " 다 자람"
	var left: String = "흙이 말라 멈춤"
	if int(entry[ClientStructureState.KEY_WATER]) > 0 and crop != null:
		left = "%.1f일 남음" % (crop.grow_sec / float(FarmingService.DAY_SEC) * (FarmRules.RIPE_PERCENT - growth) / FarmRules.RIPE_PERCENT)
	return "%s %d%% · %s · %s" % [text, growth, left, water]


## What the key does at a bed or a barrel, or what is missing for it; "" =
## nothing to do now. `item_id`: what is carried for it, "" = nothing.
static func tend_text(action: String, entry: Dictionary, definition: StructureDefinition, item_id: String, crops: CropCatalog) -> String:
	var water: int = entry[ClientStructureState.KEY_WATER]
	match action:
		FarmRules.ACTION_HARVEST:
			return "거두기"
		FarmRules.ACTION_DRAW:
			return "물 뜨기" if water > 0 else ""
		FarmRules.ACTION_PLANT:
			return "%s 심기" % crops.of_seed(item_id).display_name if not item_id.is_empty() else "심을 씨앗이 없습니다"
	if water >= definition.water_capacity:
		return ""
	return "물 주기" if not item_id.is_empty() else "줄 물이 없습니다"


static func state_label(state: String) -> String:
	return {"blueprint": "청사진", "constructing": "건설 중", "completed": "완공", "damaged": "손상", "destroyed": "파괴"}.get(state, state)
