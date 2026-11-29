class_name DonationSettings
extends Resource
## Where the client's "후원하기" (donate) button goes (user request
## 2026-11-29: "후원도 설정해줘", for this game and the other one: "둘 다").
## Client only: the server never reads it. The button is hidden while `url`
## is empty or not an https:// address, so nothing shows until the user has
## chosen a donation service and put its page here. The game never handles
## payments or account details: the button only opens the page in the
## player's browser.

const DEFAULT_PATH: String = "res://data/tuning/donation_settings.tres"
const URL_MAX_LENGTH: int = 512

## The donation page, for example a Toss / Buy Me a Coffee / Patreon page.
## Empty = no button.
@export var url: String = ""
## The button's text.
@export var label: String = "후원하기"


## True when `value` is an address the button may open: https only, no
## spaces or control characters, a host after the scheme.
static func is_valid_url(value: String) -> bool:
	if value.is_empty() or value.length() > URL_MAX_LENGTH:
		return false
	if not value.begins_with("https://"):
		return false
	var rest: String = value.substr("https://".length())
	if rest.is_empty() or rest.begins_with("/"):
		return false
	for index: int in range(value.length()):
		var code: int = value.unicode_at(index)
		if code <= 32 or code == 127:
			return false
	return true


## True when the button should be shown.
func is_enabled() -> bool:
	return is_valid_url(url) and not label.strip_edges().is_empty()


static func load_or_default(path: String = DEFAULT_PATH) -> DonationSettings:
	var loaded: Resource = ResourceLoader.load(path) if ResourceLoader.exists(path) else null
	if loaded is DonationSettings:
		return loaded as DonationSettings
	return DonationSettings.new()
