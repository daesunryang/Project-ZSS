extends TestCase
## The explosion (docs/11 §2.24): it plays once, its light goes out, and
## nothing of it stays. How it looks and sounds is for people to judge.

const FRAME_SEC: float = 1.0 / 60.0


func test_it_plays_once_and_frees_itself() -> void:
	var blast: ExplosionView = ExplosionView.new()
	tree.root.add_child(blast)
	assert_true(blast._light.light_energy > 0.0, "the flash")
	assert_true(blast._light.shadow_enabled, "walls stop the flash")
	assert_true(blast._picture.visible, "the picture")
	var left: int = ceili(maxf(ExplosionView.PICTURE_SEC, ExplosionView.SOUND.get_length()) / FRAME_SEC) + 1
	var before: float = -1.0
	var energy: float = INF
	while not blast.is_queued_for_deletion() and left > 0:
		var now: float = blast._picture.get_instance_shader_parameter(&"cursor")
		assert_true(now >= before and now <= ExplosionView.LAST_PICTURE, "pictures only go on: %f" % now)
		assert_true(blast._light.light_energy <= energy, "the flash only fades")
		before = now
		energy = blast._light.light_energy
		blast._process(FRAME_SEC)
		left -= 1
	assert_true(blast.is_queued_for_deletion(), "gone at the end")
	assert_false(blast._light.visible)
	assert_false(blast._picture.visible)
	assert_eq(before, ExplosionView.LAST_PICTURE, "every picture was shown")


func test_the_one_that_reads_ahead_is_not_seen_or_heard() -> void:
	var blast: ExplosionView = ExplosionView.unseen()
	tree.root.add_child(blast)
	assert_eq(blast._picture.layers, 0, "no camera draws the picture")
	assert_eq(blast._light.light_color, Color.BLACK, "the flash lights nothing")
	assert_true(blast._light.shadow_enabled, "shadows of a lamp are read ahead too")
	assert_false(blast._sound.playing, "no sound")
	blast._process(ExplosionView.SOUND.get_length())
	assert_true(blast.is_queued_for_deletion(), "gone like any other")
