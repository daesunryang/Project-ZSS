extends TestCase
## Which held zombie of the dead is drawn when a person disappears.

const PLAYER: String = ZombieLook.ORIGIN_PLAYER
const NPC: String = ZombieLook.ORIGIN_NPC


func test_a_person_who_disappears_frees_the_nearest_zombie_of_the_same_origin() -> void:
	var holds: ZombieRiseHold = ZombieRiseHold.new()
	holds.hold("far", PLAYER, Vector3(9.0, 0.0, 0.0), 1.0)
	holds.hold("near", PLAYER, Vector3(1.0, 0.0, 0.0), 1.0)
	holds.hold("npc", NPC, Vector3.ZERO, 1.0)
	assert_true(holds.release_nearest(PLAYER, Vector3.ZERO))
	assert_false(holds.is_held("near"))
	assert_true(holds.is_held("far") and holds.is_held("npc"))
	assert_true(holds.release_nearest(PLAYER, Vector3.ZERO))
	assert_false(holds.release_nearest(PLAYER, Vector3.ZERO), "no survivor zombie is left")
	assert_true(holds.is_held("npc"))


func test_the_time_limit_and_the_end_of_the_zombie_free_it() -> void:
	var holds: ZombieRiseHold = ZombieRiseHold.new()
	holds.hold("a", PLAYER, Vector3.ZERO, 0.5)
	holds.hold("b", NPC, Vector3.ZERO, 1.0)
	assert_false(holds.step(0.4))
	assert_true(holds.step(0.2))
	assert_false(holds.is_held("a"))
	assert_true(holds.is_held("b"))
	holds.release("b")
	assert_false(holds.is_held("b"))
	assert_false(holds.step(5.0))
